# redmine_gtt_sync

Synchronize Redmine GTT issues with external applications and services.

`redmine_gtt_sync` is the open server-side contract that external clients use
to read and write GTT geometry: QTask for QGIS, the Georeport mobile app,
QField, and other clients. It builds on
[`redmine_gtt`](https://github.com/gtt-project/redmine_gtt) and never
duplicates its geometry storage or base geo API.

## How it works

The baseline geo API (GeoJSON read/write, `bbox` and `distance` spatial
filters) comes from `redmine_gtt`. This plugin adds a client-facing
integration contract on top:

- Every endpoint runs as the authenticated user, through Redmine's own
  visibility scopes and `safe_attributes`. The plugin is a query optimizer and
  response shaper, never a privileged path.
- Access is opt-in twice: a project must enable the **GTT Sync** module, and
  the user's role must have the **Use GTT Sync** permission. This composes
  with the normal issue permissions (`view_issues`, `edit_issues`, ...) and
  never widens them.
- Clients discover what the server offers through a public capabilities
  probe, so an old client against a new server (or the reverse) degrades
  cleanly instead of breaking.

## Requirements

- Redmine 6.1 or higher (RedMica-based builds included).
- PostgreSQL with the PostGIS extension. The whole geometry stack depends on
  it (CI runs against `postgis/postgis:18-3.6`).
- `redmine_gtt` installed (hard dependency, enforced at load). The geometry
  gems (`rgeo` and friends) arrive through `redmine_gtt`'s own Gemfile.

## Installation

1. Put this plugin (and `redmine_gtt`) under the Redmine root's `plugins/`
   directory:

   ```sh
   cd /path/to/redmine/plugins
   git clone https://github.com/karida-org/redmine_gtt_sync.git
   ```

2. Install gems and restart Redmine:

   ```sh
   bundle install
   ```

3. Run the plugin's migrations, also after each update (required: the live-location contract adds a
   `users.geom_updated_on` column, and both location endpoints fail without
   it; the `gtt_sync_time_entry_keys` table is needed for time entries that
   carry an `Idempotency-Key`):

   ```sh
   bundle exec rake redmine:plugins:migrate RAILS_ENV=production
   ```

## Setup

1. **Enable the module**: in each project that should be reachable from QGIS,
   open *Settings > Modules* and enable **GTT Sync**.
2. **Grant the permission**: in *Administration > Roles and permissions*, give
   **Use GTT Sync** to the roles that may use the integration.
3. **Grant location reading (optional)**: the same screen carries **View user
   locations**, a separate permission for reading where colleagues are. Give
   it only to dispatcher-like roles. Publishing one's *own* location does not
   need this permission - it is the user's own data, and the client decides
   whether to share at all - but it does still need **Use GTT Sync**, like
   every other endpoint in this contract.
4. **Turn on OAuth sign-in (recommended)**: in *Administration > Plugins >
   Redmine GTT Sync > Configure*, click *Set up the QGIS / QTask connection*.
   This creates a public PKCE OAuth application (no secret involved) and
   advertises its client id on the capabilities probe. The button is safe to
   click again later; it re-checks and repairs the settings.
5. **Turn on mobile sign-in (optional)**: on the same settings screen, click
   *Set up the mobile app connection*. This provisions a second public PKCE
   application with a custom-scheme redirect (`georeport://oauth/callback`)
   for the Georeport mobile app and advertises it on the capabilities probe
   under `oauth.clients.mobile`. The application record stays the source of
   truth: an admin who needs a different or additional redirect can edit the
   application, and the probe advertises what the record holds. Note that
   clicking a set-up button again reconciles the managed application back to
   the plugin defaults, including its redirect list, so re-apply custom
   redirects after a repair run.
   When an update of the plugin adds a scope, click each set-up button you have
   used before once more, and let users sign in again: applications and tokens
   keep the scopes they were created with. Until then everything works as before,
   without the features the new scope is for. The button also resets custom
   redirects and a narrowed scope list, as described above. An application that
   you registered by hand needs the scope added to it, and has to be selected here
   for clients to ask for it.
6. **Point users at the Connect page**: the *Connect* item in the top menu
   (visible to users who hold the permission in a project that has the module
   enabled, and to administrators) shows the instance
   URL, client id, and scopes, and serves a downloadable QGIS OAuth2 config.

API-key authentication also works on every endpoint; OAuth is the recommended
path because users sign in with their own account and tokens carry
least-privilege scopes.

Things the plugin leaves to the server it runs on:

- **Request limits**: it has no rate limit, no limit on the size of a request
  body, and no paging for bundles. A bundle is built in memory as a whole, so its
  time and memory grow with the number of issues. Set limits in the web server or
  proxy in front of Redmine.
- **Clocks**: keep the clocks of the application servers in step (NTP). The
  change feed holds back the last ten seconds; clocks that differ by more than
  that can make it miss or delay changes.
- **Database role**: let all Redmine processes connect with the same database
  role. The feed looks for transactions that are still writing, and PostgreSQL
  shows a role only its own. Leave PostgreSQL's `track_activities` setting on,
  which is the default.
- **Time zone**: run in one without daylight saving time (UTC is the usual choice
  for containers). Redmine stores timestamps in the server's local time, so where
  clocks go back in autumn one hour repeats, and the change feed can miss issues
  that change during the second pass.

## Endpoints

All endpoints return JSON and respect the access rules above. The `.json` suffix
is optional; any other suffix is a 404.

| Endpoint | Purpose |
| --- | --- |
| `GET /gtt_sync/capabilities` | Public feature-detection probe: plugin/Redmine versions, per-endpoint flags, text formatting, OAuth parameters. The `oauth.clients` map carries one entry per advertised application kind (`desktop`, `mobile`), each with its `client_id`, `redirect_uris`, and granted `scopes`; the top-level `client_id`/`scopes` mirror the desktop entry for released QTask versions. |
| `GET /gtt_sync/projects/:id/bundle` | One optimized payload for a project: issues split by geometry type, geometry-less ("unplaced") issues, and the project boundary. Optional `query_id` applies a saved query's filters. |
| `GET /gtt_sync/bundle?query_id=N` | The same payload across all projects the user may integrate with; `query_id` is optional here too. `projects` lists the projects of the issues. Without a `query_id`, `projects_without_issues` lists the others the user could load. `can_add_issues` says whether the user has the permission to add issues there; the project schema has the details. Both bundles carry `next_since`, the token for the first change-feed request. |
| `GET /gtt_sync/issues/:id` | A single issue as a JSON-LD document: geometry (GeoJSON + EWKT), journals, relations, attachments, custom fields, and the per-user editing contract. |
| `GET /gtt_sync/issues?ids=1,2,3` | Batch form of the issue document (up to 100 ids per request), used for offline packaging. |
| `GET /gtt_sync/projects/:id/schema` | Per-project editing schema: trackers, statuses, custom fields, writable field names, and reference options for the current user. |
| `GET /gtt_sync/changes?since=<token>` | Delta feed: issues changed since a cursor, so clients resync incrementally. Optional `project_id` narrows the scope; `known_ids=1` adds the full id set for deletion reconciliation. |
| `GET /gtt_sync/time_entries` | The authenticated user's own time entries for a date range (`from`, `to`, optional `project_id` / `issue_id`), with totals over the whole filtered range. Only `user_id=me` is accepted. |
| `POST /gtt_sync/issues/:id/time_entries` | Log time on an issue. The entry is always attributed to the caller, and Redmine's own `:log_time` rules decide whether it is allowed. An `Idempotency-Key` header makes it safe to repeat. |
| `POST /gtt_sync/users/me/location` | Publish the caller's current location (a GeoJSON `Point`, or a `Feature` wrapping one). Always the caller's own user: there is no id in the path. Only the latest point is kept, so no movement history is stored. |
| `GET /gtt_sync/projects/:id/user_locations` | Project members' latest locations with a `last_heard` timestamp, for assigning work to whoever is nearby. Requires the separate `view_user_locations` permission. |

A few details matter for client authors:

- **Errors**: a request the server cannot read (a list where one value is
  expected, a malformed date or token) is a 400 with an `error` message. A
  write that Redmine refuses is a 422 with a list of `errors`. A key, token or
  password the server does not accept is a 401, also on instances that anonymous
  users may read. So is a request without credentials to a route across projects,
  unless the integration is open to anonymous users. An OAuth token without
  `use_gtt_sync`, or without `view_issues` where issue data is involved, is a
  403, and so is a user who may not read issues in any project that has the
  integration. An empty `known_ids` is therefore only sent to a user who has
  nothing there; a client may act on it. A token also needs `view_project`; on
  most Redmine versions a project is a 404 without it.
- **Nothing leaks**: ids the user may not see are omitted (batch) or answered
  with 404 (single), so existence is never revealed.
- **The editing contract is advertised, and enforced**: `editable` flags and
  `writable` field lists tell a client what this user may change, so it can
  disable the rest of its UI. The server still enforces everything on write;
  the flags only prevent a client from offering edits Redmine would reject or
  silently drop.
- **Trackers for a new issue**: `trackers` in the project schema lists every
  tracker of the project. Offer `creatable_trackers` for a new issue: a role can
  allow new issues for some trackers only, and Redmine either refuses any other
  one or, up to 7.0.4, replaces it without an error. An empty list means that this user cannot create issues there.
- **The change feed is at-least-once**: pass the `next_since` token from each
  response into the next request, apply entries idempotently by issue id, and
  follow `more` until it is false. Start from the `next_since` of the bundle you
  loaded. A plain ISO 8601 time also works for the first request; the feed then
  starts one hour before it, because a device clock can be wrong and a change can
  have been on its way while the bundle was read. Very recent
  changes appear after a short settle delay (about ten seconds). A database
  transaction that is still writing holds back what is newer than its start, for
  up to 15 minutes, so its changes do not fall behind the cursor.
- **Reconcile with `known_ids=1`**: it returns every issue id in scope. Drop
  local issues missing from it: they were deleted or left your visibility. Issues
  of a closed project leave it too, because Redmine takes `use_gtt_sync` away
  there. If the integration is open to anonymous users, a request that loses its
  credentials on the way gets the shorter list of an anonymous user, so make
  sure that your proxy passes them on. The feed and both bundles say in `user`
  (`id`, `logged_in`) whose view they show: remove nothing when that is not the
  account you signed in with. An older server does not send the key. The feed of one project leaves out its
  subprojects, although a bundle with a saved query may contain them. Fetch
  ids you do not hold (`GET /gtt_sync/issues?ids=`): an old issue can become
  visible, through a new membership for example, without being changed, and then
  it is never an entry in the feed.
- **What the feed cannot see**: it follows an issue's `updated_on`, so a change
  that Redmine makes without touching the issue is not an entry. Renaming a
  user, version, category or custom field is one example. Load a fresh bundle
  from time to time to pick these up.
- **Log time once**: a client that gets no answer cannot know whether its time
  was logged. Send an `Idempotency-Key` header (a new UUID for each entry), and
  repeat the same request with the same key. The first request is answered with
  201, a repeated one with 200 and the entry of the first. The same key with
  another entry or issue is a 422, and a 410 means that the entry was logged but
  has been deleted or moved since, or belongs to someone else now. Only Redmine's
  own fields of a time entry are compared, not those another plugin adds. A key
  has 1 to 255 printable ASCII characters without spaces; any other is a 400.
  Until the plugin's migrations have been run, a request with a key is a 503. A refused entry (422) does not use up its key.
  A repeated request still needs access: a 403 or 404 does not tell whether the
  first one was logged.
  Send `spent_on` yourself, since the default is the day the request arrives.
  Keys belong to one user and are kept for at least 90 days; older ones are
  deleted when a later entry is saved with a key. Look for
  `time_entry_idempotency_key` in the capabilities: an older server ignores the
  header and logs the time again.

Planned (tracked in issues): a read-only OGC API - Features endpoint (#11),
and - each gated on real-world demand or evidence - a server-side project
GeoPackage export (#16), a bulk geometry write (#9), and a paged bundle for
large issue sets (#35).

## Development

Install this plugin alongside `redmine_gtt` under a Redmine checkout's
`plugins/` directory, then run the plugin test suite from the Redmine root:

```sh
bundle exec rails redmine:plugins:migrate RAILS_ENV=test
bundle exec rails test plugins/redmine_gtt_sync/test
```

Style is checked with RuboCop, using the configuration in this repository:

```sh
rubocop -c plugins/redmine_gtt_sync/.rubocop.yml plugins/redmine_gtt_sync
```

Code layout:

- `app/controllers/` - the HTTP layer: parameter checks, access gates, and
  wiring. No response shaping.
- `lib/redmine_gtt_sync/` - one module per concern (capabilities report,
  OAuth advertisement, issue document, bundles, schema, geometry encoding,
  asset mirroring). These modules shape data; permissions are delegated to
  Redmine's own model methods and the acting user is always passed in
  explicitly.
- `test/unit/` - shaping logic against typed doubles (`test/doubles.rb`).
- `test/functional/` - controllers against real Redmine fixtures, including a
  role-permission matrix that pins the advertised editing contract to what
  Redmine actually enforces.

User-facing strings live in `config/locales/en.yml` and `ja.yml`; a test
keeps the two files on the same key set, so add every new string to both.

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).
