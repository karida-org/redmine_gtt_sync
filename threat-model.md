# Threat model: redmine_gtt_sync

## 1.1 Header

- **Project**: redmine_gtt_sync, version 0.6.0 (`init.rb` `version`) plus the
  contract extensions merged after that release (pull requests 114 to 118),
  repository <https://github.com/karida-org/redmine_gtt_sync>. A Redmine
  plugin, licensed GPL-3.0-or-later.
- **Version binding**: commit `69d150661e472215b205fb57b2c8db4835700389`
  (2026-12-24). A report against version *N* is triaged against the
  model as it stood at *N*, not HEAD. Uncommitted work and unmerged branches
  are not modeled.
- **Date**: 2026-12-24 (first accepted 2026-12-16).
- **Authors**: first draft produced for the maintainer (Daniel Kastl) with AI
  assistance, in draft-first mode; ratified by the maintainer in 2026-12,
  who answered the open questions in two batches. Corrected on 2026-12-24
  after a code review: the two disclaimers for issues #104 and #105 were
  removed because both are fixed, and the statements on authorization, input
  size and timing were brought in line with the code. Extended the same day for
  pull requests 114 to 118: the `Idempotency-Key` of a time entry and its
  table, the new keys in the read endpoints, and two more OAuth scopes. The
  statements added there are **documented**, none is a new maintainer ruling.
- **Generation metadata**:
  - Model/agent: Claude Opus 5.5 (`claude-opus-5-5`), run inside Claude Code.
  - Effort level: session default (not pinned by the run).
  - Plugins/skills: the Alpha-Omega `threat-model` plugin, version 1.2.1 at
    commit `192fd60cd0afe8851128ce4c68ed68c174c11948`, with the specialists
    `threat-model-recon`, `threat-model-surface`, `threat-model-interview`
    (draft-first mode), `threat-model-authoring`, `threat-model-backtest` and
    `threat-model-sidecar`; the Geolonia question-bank extension
    (`threat-model-geolonia`), sections A (hosted service), C (multi-tenant
    service) and G (meta). The plugin validator and exporter were run from the
    same checkout. Redmine core behaviour was read from the `6.1-stable`
    branch of the upstream Redmine repository. No other tool fed content into
    the model. The correction and the extension of 2026-12-24 were made
    with Claude Opus 5.6 (`claude-opus-5-6`) and the same plugin commit; the
    host behaviour the correction names was tried on Redmine 6.1.7, 7.0.0 and
    7.0.4.
- **Reporting cross-reference**: §1.11 (claimed-property) findings go to the
  maintainers privately, as `SECURITY.md` describes: GitHub private
  vulnerability reporting on this repository, or e-mail with a subject that
  starts with "Security". §1.3 and §1.12 findings are closed by citing this document.
- **Status**: accepted, 2026-12, after the maintainer answered every open
  question: wave 1 with two changes, waves 2 to 4 by accepting the proposed
  answers. Any disposition that closes a report
  against the reporter must be licensed by a **documented** or **maintainer**
  claim; an **inferred** claim may escalate a report but never close it, and
  an **assumption** closes only what the triage policy below permits.
- **Triage policy**: `strict`. An **assumption** behaves like an **inferred**
  claim: it escalates and never closes.
- **Provenance legend**: *(documented, source)* = stated in the named
  maintainer-authored source (a `README.md` section, a doc comment or code
  comment in the source, a commit message); *(maintainer, YYYY-MM)* =
  confirmed by a maintainer in answer to a question from this process;
  *(assumption, QN)* would mark a conservative default awaiting ratification
  through question `QN`; *(inferred, QN)* would mark a claim reasoned from
  code or the absence of a feature, left open as question `QN`. No
  **assumption** or **inferred** claim remains in this revision.
- **Glossary**: a short plain-language key is inlined at the end of this
  document (see "Glossary" after §1.19).
- **Confidence**: 202 documented / 63 maintainer / 0 inferred / 0 assumption. Counting rule: one tag per parenthesized provenance marker in the body (§1.2 onward, header excluded), table cells and bullets alike; the plugin validator counts the same way.
- **Backtest note**: routed a 27-item corpus (10 items with a real historical outcome, taken from this repository's security-relevant fix commits, 17 synthesized, 2 of them added when wave 1 was applied) in 14 clusters across all 7 in-scope component families, and re-ran it after each batch of answers. Dispositions: 12 `VALID`, 0 `VALID-HARDENING`, 1 `OUT-OF-MODEL: trusted-input`, 1 `OUT-OF-MODEL: adversary-not-in-scope`, 1 `OUT-OF-MODEL: unsupported-component`, 2 `OUT-OF-MODEL: non-default-build`, 1 `OUT-OF-MODEL: dependency-contract`, 5 `BY-DESIGN: property-disclaimed`, 4 `KNOWN-NON-FINDING`, 0 `MODEL-GAP`. Fail-safe figure: 0 of the 10 historically-fixed items routed to a closing disposition (all 10 `VALID`). In the correction of 2026-12-24 the changed areas were routed again: the two items for the removed disclaimers are now `VALID`. The other 15 synthesized items close under the `strict` policy; 8 of the 17 did not close in the draft (7 escalated, 1 `MODEL-GAP`) and close now on maintainer claims, including the scanner report about the SQL fragment in the change feed, which was a `MODEL-GAP` and is now the known non-finding `change-feed-sql-fragment`. For the extension three more synthesized reports were routed, outside the figures above, and all are `VALID`: a key of one user returns the entry of another (`own-data-writes-and-reads`), two simultaneous requests with one key log the time twice (`time-entry-repeat-safe`), and `projects_without_issues` names a project the user may not see (`no-existence-leak`). The routing table stays producer-side in an ignored file, as the plugin's leave-out rule requires; only these aggregate figures are published.
- **Sibling models**: the QTask client for QGIS keeps its own threat model in
  its own repository, drafted at the same time as this one. This model covers
  the server side of the sync contract; the client model covers what QTask
  does with the payloads, the tokens and the offline packages on the user's
  machine.

redmine_gtt_sync is a Redmine plugin that gives external clients (QTask for
QGIS, the Georeport mobile app, QField through offline packages) one JSON
contract for reading GTT issues and their geometry. It loads a project, or a
saved query, in one permission-scoped bundle, serves a JSON-LD document per
issue, a per-project editing schema and a delta feed, and accepts two writes of
its own: time entries and the caller's own location. Issue, geometry, note,
attachment and project-boundary writes go through Redmine's stock REST API and
the `redmine_gtt` plugin, not through this one. The Redmine operator who
installs the plugin, and the authors of the clients that call it, are the
integrators.

> **Triager quick-start.** Given an inbound finding:
>
> 1. Read the triage policy above (`strict`). It decides what an
>    **assumption** may do in step 9.
> 2. Locate the sink: look up its row in the §1.7 input-trust table, or the
>    §1.8 output table for "downstream may assume X" findings.
> 3. Locate the contract dimension (numeric domain, failure atomicity,
>    topology, callback execution, serialization, lifecycle, concurrency,
>    resource complexity, and this model's `x-` dimensions) and follow the
>    component's matrix row in §1.7 to the owning claim.
> 4. Check the attacker capability and the control kind against §1.7 and
>    §1.10. Distinguish data from size, rate, identity and resource name.
> 5. Check the affected component against §1.2 and §1.3, and any required
>    configuration against §1.6. A finding in an issue write is almost always
>    Redmine core or `redmine_gtt` (§1.3).
> 6. If the root cause is in a dependency, apply §1.9.
> 7. Apply the §1.17 precedence order, beginning with an exact §1.15 match.
> 8. Assign exactly one §1.17 disposition and cite the licensing section. If
>    none fits, assign `MODEL-GAP` and trigger §1.16; do not improvise.
> 9. **Before closing, check the provenance of the licensing claim.** This
>    applies to every `OUT-OF-MODEL: *`, `BY-DESIGN: *` and
>    `KNOWN-NON-FINDING` route; `VALID` and `MODEL-GAP` are unaffected.
>    - **documented** or **maintainer**: close.
>    - **inferred**: escalate, never close, under either policy.
>    - **assumption**: escalate under `strict` (this model). Under `relaxed`
>      it could provisionally close a low-blast-radius route, never
>      `KNOWN-NON-FINDING`, a security-critical `property-disclaimed`, or
>      `dependency-contract`.
>    - A disclaimer resting only on the docs being **silent** never closes a
>      security-critical report (the silence floor in §1.17).
>
> Record the outcome as `closed`, `provisional` or `escalated`. An escalated
> finding keeps its disposition; it is not a `MODEL-GAP`.

## 1.2 Scope and intended use

The plugin runs inside one Redmine process, next to `redmine_gtt`, on
Redmine 6.1 or higher (RedMica-based builds included) with PostgreSQL and
PostGIS *(documented, README.md, Requirements)*. It is the server-side
contract that external clients use to read and write GTT geometry; it builds
on `redmine_gtt` and never duplicates its geometry storage or base geo API
*(documented, README.md, opening paragraph)*. Every contract endpoint runs as
the acting Redmine user (the authenticated user, or the anonymous user where
the operator allows it), through Redmine's own visibility scopes and safe
attributes, and the capabilities probe is public; the plugin is a query optimizer and response shaper, never a
privileged path *(documented, README.md, How it works)*.

Roles, as the integrator split requires:

- **Redmine operator and administrators (trusted for the instance)**:
  install the plugin, enable the module per project, grant the permissions,
  provision the OAuth applications and choose which ones the probe advertises
  *(documented, README.md, Setup)*.
- **API client user (trusted only for what Redmine grants)**: a Redmine
  account that reaches the endpoints with an API key or an OAuth token. The
  plugin trusts it for exactly the projects and permissions its roles hold,
  narrowed by the token's scopes over OAuth *(documented, README.md, How it
  works)*.
- **State author (untrusted, no credential of the sync API needed)**: anyone
  who can write issue subjects, descriptions, notes, custom-field values,
  attachment file names, project names or user names in Redmine, by any
  route Redmine offers. Their text reaches every sync client unchanged
  *(maintainer, 2026-12)*.
- **Client author (integrator)**: QTask, the Georeport mobile app and any
  other client. They consume the payloads and must treat the editing
  contract as advice and the text as untrusted *(documented, README.md,
  Endpoints)*.

| Component family | Representative entry point | Touches outside the process? | In model? | Provenance |
| --- | --- | --- | --- | --- |
| `capabilities-probe` | `GttSyncController#capabilities` and `RedmineGttSync::Capabilities.report` | database reads (plugin settings, OAuth application records, whether the table for keys exists) | in | *(documented, README.md, Endpoints)* |
| `integration-gate` | the `gtt_sync` project module and its two permissions in `init.rb`, and the gate helpers `integration_allowed?`, `integration_allowed_globally?` and `module_allowed?` in `app/controllers/gtt_sync_controller.rb` | database reads | in | *(documented, README.md, How it works)* |
| `read-contract` | the bundle, query-bundle, issue, issue-batch, schema and change-feed actions, and the shaping modules `IssueDocument`, `ProjectBundle`, `QueryBundle`, `ProjectSchema`, `CustomFields`, `ReferenceOptions`, `ChangeFeed` and `Geometry` in `lib/redmine_gtt_sync/` | database reads | in | *(documented, README.md, Development)* |
| `time-entries` | `GttSyncController#time_entries` and `#create_time_entry`, `RedmineGttSync::TimeEntries`, the model `GttSyncTimeEntryKey` and the migration that creates its table | database reads and inserts, deletion of expired keys, schema migration | in | *(documented, README.md, Endpoints)* |
| `user-locations` | `GttSyncController#publish_location` and `#user_locations`, `RedmineGttSync::UserLocations`, and the migration that adds `users.geom_updated_on` | database reads and updates, schema migration | in | *(documented, README.md, Endpoints)* |
| `oauth-setup` | `GttSyncSettingsController`, `RedmineGttSync::OAuth`, the settings partials, the Connect page `GttSyncConnectController` and its script | database writes (OAuth applications, plugin settings), HTML pages | in | *(documented, README.md, Setup)* |
| `asset-mirror` | `RedmineGttSync::Assets.mirror`, called at boot from `init.rb` | filesystem under `public/plugin_assets/` | in | *(documented, `lib/redmine_gtt_sync/assets.rb` module comment)* |
| `redmine-core` | Redmine's REST API for issue, note, attachment and project writes, `safe_attributes`, `lock_version` checks, API-key and OAuth authentication, Doorkeeper | network, database | out (see §1.3) | *(documented, README.md, How it works)* |
| `redmine-gtt` | geometry storage, the GeoJSON write path and the base geo API of `redmine_gtt` | database | out (see §1.3) | *(documented, README.md, opening paragraph)* |
| `clients` | QTask, the Georeport mobile app, QGIS, QField | user machines | out (see §1.3) | *(documented, README.md, opening paragraph)* |
| `tests-and-ci` | `test/`, `.github/`, `.rubocop.yml`, `.pre-commit-config.yaml`, `.pinact.yml` | n/a | out (see §1.3) | *(maintainer, 2026-12)* |

## 1.3 Out of scope (explicit non-goals)

- **Not the issue write path.** The plugin has no endpoint that creates,
  updates or deletes an issue, a note, an attachment, a geometry or a project
  boundary. Clients send those writes to Redmine's stock REST API, with the
  `redmine_gtt` `geojson` safe attribute for geometry *(documented,
  `lib/redmine_gtt_sync/project_schema.rb` `can_edit_project` comment)*.
  Optimistic locking on `lock_version` is Redmine core's: the plugin only
  advertises the value *(documented, `lib/redmine_gtt_sync/capabilities.rb`
  `geometry_only_patch` comment)*. Findings in those writes are
  `OUT-OF-MODEL: unsupported-component` and go to Redmine or `redmine_gtt`.
- **Not an authentication or OAuth server.** API keys, OAuth tokens,
  Doorkeeper, PKCE enforcement, token lifetime, refresh, revocation and the
  consent screen belong to Redmine core; the plugin only provisions public
  OAuth applications and advertises their parameters *(documented,
  `lib/redmine_gtt_sync/oauth.rb` `advertisement` comment)*. A plugin that
  adds external sign-in to Redmine is a separate product and not modeled here
  *(maintainer, 2026-12)*.
- **Not a permission model.** Visibility, workflow, field permissions and
  private-note rules are delegated to Redmine's own model methods rather
  than reimplemented *(documented, `lib/redmine_gtt_sync/issue_document.rb`
  `editable` comment)*. A defect in a Redmine rule the plugin calls
  conformantly is `OUT-OF-MODEL: dependency-contract` (§1.9).
- **Not a geometry store.** Geometry lives in `redmine_gtt` columns; the
  plugin serializes it with RGeo *(documented, README.md, opening
  paragraph)*.
- **Clients are integrators, not components.** QTask, the Georeport app,
  QGIS and QField parse the payloads and hold the tokens; their defects are
  theirs, and the QTask side has its own model (§1.1) *(documented, README.md,
  opening paragraph)*.
- **Shipped-but-unsupported code.** `test/` and the CI configuration under
  `.github/` are development tooling and never load in a production Redmine
  *(maintainer, 2026-12)*.
- **Planned endpoints are not modeled.** The capabilities probe keeps flags
  for planned or dropped endpoints (OGC API Features, bulk geometry write,
  WFS-T) that report `false` until a route exists *(documented,
  `lib/redmine_gtt_sync/capabilities.rb` `CONTRACT_ROUTES` comment)*.
- **Threats not defended against**, each with a reason: a hostile Redmine
  administrator or host (already controls the database and the code); a
  hostile client application the user chose to authorize (it holds the user's
  token by the user's choice); side-channel observation of response timing;
  and attacks on the network between client and server, which the operator's
  TLS setup handles *(maintainer, 2026-12)*.

## 1.4 Trust boundaries and data flow

Two kinds of request reach the plugin: unauthenticated requests and requests
Redmine authenticated with an API key, an OAuth token or HTTP Basic
credentials. An unauthenticated request runs as Redmine's anonymous user. It
gets data from the capabilities probe always, and from the project-scoped and
cross-project read routes only when the instance does not require users to
sign in and an administrator granted `use_gtt_sync` (and, for issue data,
`view_issues`) to the Anonymous role on a public project with the module
enabled: a supported configuration (§1.6) in which the same gate and
visibility rules apply to the anonymous user. Publishing a location and the
Connect page always require a signed-in user *(maintainer, 2026-12)*. A third, indirect source is every Redmine
user who writes issue content that the plugin later serializes. Data leaves as
JSON responses to clients and, on two endpoints, as rows the plugin writes.

```mermaid
flowchart LR
  subgraph untrusted["Untrusted (§1.10 in-scope actors)"]
    Anon["Any HTTP client"]
    Author["State authors: any Redmine user who writes issue content"]
  end
  subgraph auth["Authenticated by Redmine core"]
    Client["API client user: API key or OAuth token"]
  end
  subgraph redmine["Redmine process (trust boundary = Redmine's auth and visibility)"]
    Probe["capabilities-probe"]
    Gate["integration-gate: module, use_gtt_sync, view_issues, token scopes"]
    Read["read-contract: bundles, issue documents, schema, change feed"]
    Time["time-entries"]
    Loc["user-locations"]
    Setup["oauth-setup: admin provisioning, Connect page"]
    Assets["asset-mirror (boot)"]
    Core["Redmine core: visibility scopes, safe_attributes, Doorkeeper"]
    Db[("PostgreSQL + PostGIS")]
  end
  subgraph trusted["Trusted (operator-controlled)"]
    Admin["Redmine administrators"]
    Fs["public/plugin_assets"]
  end
  Anon --> Probe
  Client --> Gate --> Read
  Gate --> Time
  Gate --> Loc
  Read --> Core --> Db
  Time --> Core
  Loc --> Db
  Author -->|"issue text, names, files"| Db
  Admin --> Setup --> Db
  Assets --> Fs
```

Trust transitions: a request becomes "authenticated as user U" only when
Redmine core resolves an API key, an accessible OAuth token or HTTP Basic
credentials, and only when the REST web service setting is on *(maintainer, 2026-12)*. A
request that carries a credential Redmine does not accept is refused with 401
on every contract route except the probe; it is never served as the anonymous
user *(documented, `app/controllers/gtt_sync_controller.rb`
`require_accepted_credentials` comment)*. A request without any credential is
refused the same way on the cross-project routes, unless the anonymous user may
use the integration in some project *(documented,
`app/controllers/gtt_sync_controller.rb` `integration_allowed_globally?`
comment)*. Where the anonymous user may, a request that
lost its credential on the way gets an anonymous answer, with a shorter
`known_ids`; the feed and both bundles name the account they were made for in
`user`, so a client can tell *(documented, README.md, Endpoints)*. The contract routes exist for the
JSON format only, with or without the `.json` suffix, so a browser session
never authenticates them *(documented, `config/routes.rb` contract routes
comment)*. It becomes "integration
client for project P" only when U holds `use_gtt_sync` on P, which already
requires the `gtt_sync` module to be enabled on P *(documented,
`app/controllers/gtt_sync_controller.rb` `integration_allowed?` comment)*.
Publishing a location and the Connect page name no project: they need U to hold
`use_gtt_sync` on at least one project that enables the module, and the Connect
page also opens for an administrator *(documented, `lib/redmine_gtt_sync.rb`
`usable_by?` comment)*. Before anything is looked up, every contract route
checks that an OAuth token carries `use_gtt_sync` and, except on the two
location routes, `view_issues` *(documented,
`app/controllers/gtt_sync_controller.rb` `require_token_scopes` comment)*. The
data of the cross-project branches is then limited, project by project, to
projects where U holds `use_gtt_sync` and the module is enabled *(documented,
`app/controllers/gtt_sync_controller.rb` `gtt_sync_project_ids` comment)*.
Issue data additionally requires `view_issues` on P *(documented,
`app/controllers/gtt_sync_controller.rb` `integration_allowed?` comment)*.
Over OAuth a user's role permissions count only as far as the token's scopes
reach *(documented, README.md, Setup)*. Issue content written by a
state author is never promoted: it stays untrusted all the way to the client
*(maintainer, 2026-12)*.

Reachability precondition per component:

- `capabilities-probe`: reachable from any HTTP request, without credentials,
  even when the instance requires users to sign in (`app/controllers/gtt_sync_controller.rb:12`).
- `integration-gate`: reachable from any request to a contract endpoint,
  authenticated or anonymous.
- `read-contract`: reachable from a request that passed the gate for at least
  one project: an authenticated one, or an anonymous one when the instance
  does not require sign-in and the Anonymous role holds the integration
  permissions on a public project; also from issue content a state author
  wrote.
- `time-entries`: reachable from a request that passed the gate, including an
  anonymous one under the same conditions as `read-contract`; the list shows
  only the caller's own entries, and the create path also needs `log_time` on
  the issue.
- `user-locations`: publishing is reachable from any signed-in user with
  `use_gtt_sync` on a project that enables the module; reading needs both
  `use_gtt_sync` and `view_user_locations` on the project.
- `oauth-setup`: provisioning is reachable only by an administrator; the
  Connect page by an administrator, or by a signed-in user with
  `use_gtt_sync` on a project that enables the module.
- `asset-mirror`: reachable only at boot; no request reaches it.

## 1.5 Assumptions about the environment

- **Runtime**: Redmine 6.1 or higher, Rails as bundled, Ruby as the Redmine
  release requires, PostgreSQL with PostGIS; CI runs Redmine 6.1 and 7.0
  against `postgis/postgis:18-3.6` *(documented, README.md, Requirements)*.
  The plugin refuses to load without `redmine_gtt` (`init.rb:45`)
  *(documented, README.md, Requirements)*.
- **Processes and threads**: Redmine's application server may run several
  processes and threads; the plugin keeps no cache of its own across
  requests, so every request reads the database afresh *(maintainer, 2026-12)*.
- **Clocks**: `updated_on` is stamped by the application server that writes;
  the feed compares it with the clock of the application server that answers.
  Rows younger than ten seconds are held back, so clocks that differ by more
  than that can lose or delay feed entries *(documented, README.md, Setup)*.
- **Open transactions**: the feed also holds back what is newer than the start
  of the oldest transaction that is still writing, for up to 15 minutes. It
  finds that transaction in `pg_stat_activity`, which shows a database role its
  own sessions, so all Redmine processes must use one role *(documented,
  `lib/redmine_gtt_sync/change_feed.rb` `oldest_open_write` comment)*.
- **Time zone**: the server runs in a zone without daylight saving time.
  Elsewhere one hour repeats in autumn, and the feed can miss changes made in
  its second pass *(documented, README.md, Setup)*.
- **Instance origin**: IRIs, attachment links and advertised OAuth endpoints
  are built from Redmine's own protocol and host-name settings, not from the
  request (`lib/redmine_gtt_sync.rb:12`) *(documented, `lib/redmine_gtt_sync.rb`
  `canonical_base_url` comment)*.
- **Filesystem**: at boot the plugin links or copies its `assets/` folder to
  `public/plugin_assets/redmine_gtt_sync` under the Redmine root
  *(documented, `lib/redmine_gtt_sync/assets.rb` module comment)*.

No-surprise side-effects inventory. These are negative claims about observed
behaviour of the plugin's own sources (`app/`, `lib/`, `config/`, `db/`,
`assets/` and `init.rb`, 30 files, all read). Redmine, Rails and the gems
named in §1.9 can do more on the plugin's behalf.

- **No child processes and no dynamic code loading.** A search of the
  shipped Ruby for `system(`, `spawn`, `exec(`, backticks, `Open3`,
  `IO.popen`, `eval`, `instance_eval`, `class_eval`, `send(` and
  `constantize` finds nothing outside comments *(maintainer, 2026-12)*.
- **No outbound network requests.** No HTTP client is used; the plugin only
  answers requests *(maintainer, 2026-12)*.
- **No environment reads.** No `ENV[` access *(maintainer, 2026-12)*.
- **Database writes**: time entries through `TimeEntry#save`; the caller's
  `users.geom` and `users.geom_updated_on` through `update_columns`, which
  skips validations and callbacks on purpose (`lib/redmine_gtt_sync/user_locations.rb:74`);
  Doorkeeper application records and the plugin settings, by administrators
  only; one migration that adds `users.geom_updated_on` *(documented,
  `lib/redmine_gtt_sync/user_locations.rb` `publish` comment)*. A second
  migration creates the table `gtt_sync_time_entry_keys`. A time entry sent
  with an `Idempotency-Key` adds one row there: the user id, the key, a SHA-256
  hash of the issue id and the entry's fields, the id of the entry and the time.
  Rows older than 90 days are deleted when a later entry is saved with a key,
  of any user, so on a quiet server they stay longer *(documented,
  `app/models/gtt_sync_time_entry_key.rb` class comment, README.md, Endpoints)*.
- **Filesystem writes**: only the asset mirror at boot, which may remove and
  re-create `public/plugin_assets/redmine_gtt_sync` and stages copies next
  to it (`lib/redmine_gtt_sync/assets.rb:85`) *(documented,
  `lib/redmine_gtt_sync/assets.rb` `copy` comment)*.
- **Logs**: a warning when a history label cannot be resolved and when the
  asset mirror fails *(maintainer, 2026-12)*, and when the database refuses the
  look at open transactions *(documented, `lib/redmine_gtt_sync/change_feed.rb`
  `oldest_open_write` comment)*.
- **Process-wide state**: the plugin registers a Zeitwerk inflection that
  maps the file name `oauth` to the constant `OAuth` for the whole
  application (`init.rb:16`) *(documented, `init.rb` inflection comment)*.

## 1.6 Build-time and configuration variants

There are no build-time switches. Behaviour is selected by Redmine settings,
by the module and permission grants, and by the OAuth application records.
**Support posture, not defaultness, decides routing.** Every knob below is
supported for production unless marked otherwise.

| Knob | Default | Effect on the model | Stance | Provenance |
| --- | --- | --- | --- | --- |
| Redmine setting "Enable REST web service" | off in a fresh Redmine | required for API-key and OAuth authentication on every contract endpoint; when off, Redmine accepts no API key, OAuth token or HTTP Basic credential and a request that sends one is refused with 401 | required | *(maintainer, 2026-12)* |
| `gtt_sync` project module | off per project | gates every contract endpoint for that project | supported | *(documented, README.md, Setup)* |
| `use_gtt_sync` permission | not granted | gates every contract endpoint; may be granted to any role, including Non member and Anonymous, for public integration (`init.rb:58`) | supported, including Non member and Anonymous | *(documented, `init.rb` project_module comment)* |
| `view_user_locations` permission | not granted | lets a role read the latest location of every active project member | supported for dispatcher-like member roles | *(documented, README.md, Setup)* |
| `view_user_locations` granted to Non member or Anonymous | not granted | would expose member locations to non-members or to anyone on a public project | unsupported | *(maintainer, 2026-12)* |
| Advertised desktop and mobile OAuth applications (`oauth_application_uid`, `oauth_mobile_application_uid`) | empty: no client id advertised | only public applications are advertised; a stale or confidential uid advertises nothing. With none selected, the probe advertises the scope list without the scopes added after 0.6.0, because an application registered by hand may lack them | supported | *(documented, `lib/redmine_gtt_sync/capabilities.rb` `advertised_oauth_client_id` comment, `lib/redmine_gtt_sync/oauth.rb` `ADDED_SCOPES` comment)* |
| Scope allowlist of a managed OAuth application | the plugin's `SCOPES` list (`lib/redmine_gtt_sync/oauth.rb:45`) | an administrator may narrow it; the probe then advertises only the granted scopes | supported | *(documented, `lib/redmine_gtt_sync/oauth.rb` `scope_status` comment)* |
| The `admin` scope added to a managed application | not present | a token carrying `admin` makes an administrator act as one, so token scopes no longer narrow access (Redmine core `User#admin?`) | unsupported | *(maintainer, 2026-12)* |
| Extra redirect URIs on a managed application | the plugin's loopback or custom-scheme URI | advertised as stored; reset by the next click on the set-up button | supported | *(documented, README.md, Setup)* |
| API-key authentication | allowed on every endpoint | carries the user's full role permissions; no scope narrowing | supported; OAuth recommended | *(documented, README.md, Setup)* |
| Redmine protocol setting | `http` in a fresh Redmine | IRIs and advertised OAuth endpoints use it; `http` sends tokens and data in clear | `https` required in production | *(maintainer, 2026-12)* |
| Redmine "Authentication required" setting | off | does not affect the probe, which stays public; other endpoints still require the gate | supported either way | *(documented, `app/controllers/gtt_sync_controller.rb` class comment)* |
| Redmine text formatting setting | instance choice | reported on the probe so a client can turn off Markdown rendering | supported | *(documented, `lib/redmine_gtt_sync/capabilities.rb` `formatting_info` comment)* |

The less secure default is the public probe: it answers without credentials
on every instance, by design *(documented, README.md, Endpoints)*.

## 1.7 Assumptions about inputs

Inputs arrive on one HTTP surface (15 routes, all tabled below, counted by
route and method), from the Redmine database (issue content written by state
authors, and trusted configuration), and from the filesystem at boot.
Nothing is left untabled.

| Entry point | Input operand | Attacker-controllable? | Control kind | Caller must enforce | Provenance |
| --- | --- | --- | --- | --- | --- |
| every contract route (`integration-gate`) | credential: API key header or parameter, or OAuth bearer token, resolved by Redmine core | yes | x-identity | none: integration-gate-enforced | *(documented, README.md, How it works)* |
| every contract route | HTTP Basic credentials (user name and secret, or an API key as the user name), resolved by Redmine core | yes | x-identity | none: integration-gate-enforced | *(maintainer, 2026-12)* |
| every contract route | OAuth token scopes, attached by Redmine core | yes, by the token holder within what the application allows | x-identity | none: oauth-scope-ceiling | *(documented, `app/controllers/gtt_sync_controller.rb` `publish_location` comment)* |
| `GET /gtt_sync/capabilities` (`capabilities-probe`) | request line and headers; nothing is read from the request | yes | data, rate | rate-limit and restrict the instance at the edge | *(documented, README.md, Endpoints)* |
| `GET /gtt_sync/projects/:id/bundle` (`read-contract`) | `:id`, a project identifier or numeric id, resolved inside `Project.visible` (`app/controllers/gtt_sync_controller.rb:633`) | yes | data, resource-name | none: no-existence-leak | *(documented, `app/controllers/gtt_sync_controller.rb` `find_visible_project` comment)* |
| project bundle and `GET /gtt_sync/bundle` | `query_id`, resolved inside `IssueQuery.visible`; the result is filtered per project by `use_gtt_sync` (`app/controllers/gtt_sync_controller.rb:127`) | yes | data, resource-name | none: subproject-gate-on-query-results | *(documented, `app/controllers/gtt_sync_controller.rb` `project_bundle` comment)* |
| project bundle and `GET /gtt_sync/bundle` | the number of issues in scope; no cap and no paging | yes, by an integration user | size | rate-limit and restrict the instance at the edge | *(documented, README.md, Endpoints)* |
| `GET /gtt_sync/issues/:id` | `:id`, resolved inside `Issue.visible`; hidden or missing answers 404 | yes | data, resource-name | none: no-existence-leak | *(documented, README.md, Endpoints)* |
| `GET /gtt_sync/issues` | `ids`: comma-separated positive integers, at most 100 raw tokens, malformed tokens answer 400 (`app/controllers/gtt_sync_controller.rb:78`) | yes | data, size | none: request-caps | *(documented, `app/controllers/gtt_sync_controller.rb` `issue_documents` comment)* |
| `GET /gtt_sync/projects/:id/schema` | `:id` as for the bundle | yes | data, resource-name | none: no-existence-leak | *(documented, README.md, Endpoints)* |
| `GET /gtt_sync/changes` | `since`: a feed token or an ISO 8601 time between the years 1 and 9999, malformed answers 400 (`lib/redmine_gtt_sync/change_feed.rb:61`) | yes | data, serialized-state | none: strict-parameter-validation | *(documented, `lib/redmine_gtt_sync/change_feed.rb` `parse_cursor` comment)* |
| `GET /gtt_sync/changes` | `project_id` and `known_ids`; `known_ids` is on only for `1` or `true` and returns every id in scope | yes | data, size | rate-limit and restrict the instance at the edge | *(documented, `app/controllers/gtt_sync_controller.rb` `changes` comment)* |
| `GET /gtt_sync/time_entries` (`time-entries`) | `user_id` other than `me` or the caller's own id answers 400 (`app/controllers/gtt_sync_controller.rb:226`) | yes | data, x-identity | none: own-data-writes-and-reads | *(documented, README.md, Endpoints)* |
| `GET /gtt_sync/time_entries` | `from`, `to` as ISO dates between the years 1 and 9999; `project_id`; `issue_id`; anything malformed answers 400 | yes | data | none: strict-parameter-validation | *(documented, `app/controllers/gtt_sync_controller.rb` `parse_iso_date` comment)* |
| `POST /gtt_sync/issues/:id/time_entries` | `:id` inside `Issue.visible`; body attributes through `safe_attributes` after removing `user_id`, `issue_id`, `project_id` and `id` (`app/controllers/gtt_sync_controller.rb:312`) | yes | data, x-identity | none: own-data-writes-and-reads | *(documented, `app/controllers/gtt_sync_controller.rb` `create_time_entry` comment)* |
| `POST /gtt_sync/issues/:id/time_entries` | `Idempotency-Key` header, optional: 1 to 255 printable ASCII characters without spaces, anything else answers 400 (`app/controllers/gtt_sync_controller.rb:277`); looked up among the caller's own keys only | yes | data | none: time-entry-repeat-safe | *(documented, README.md, Endpoints; `app/models/gtt_sync_time_entry_key.rb` class comment)* |
| `POST /gtt_sync/users/me/location` (`user-locations`) | `location` or `geojson`: a GeoJSON Point or a Feature wrapping one; coordinates numeric and in range (`lib/redmine_gtt_sync/user_locations.rb:111`) | yes | data, serialized-state | none: location-input-validated | *(documented, `lib/redmine_gtt_sync/user_locations.rb` `publish` comment)* |
| `POST /gtt_sync/users/me/location` | publish rate; every request overwrites the point | yes | rate | rate-limit and restrict the instance at the edge | *(maintainer, 2026-12)* |
| `POST /gtt_sync/users/me/location` | the coordinates themselves: whatever the client claims | yes | data | treat published locations as claims | *(maintainer, 2026-12)* |
| `GET /gtt_sync/projects/:id/user_locations` | `:id` inside `Project.visible`; `view_user_locations` on that project (`app/controllers/gtt_sync_controller.rb:379`) | yes | data, resource-name | none: integration-gate-enforced | *(documented, `app/controllers/gtt_sync_controller.rb` `user_locations` comment)* |
| `GET /gtt_sync/connect` and `GET /gtt_sync/connect/qgis_config` (`oauth-setup`) | a browser session of an administrator, or of a user with `use_gtt_sync` on a project that enables the module | yes | data | none: integration-gate-enforced | *(documented, `app/controllers/gtt_sync_connect_controller.rb` class comment)* |
| `POST /gtt_sync/oauth_application` and `POST /gtt_sync/mobile_oauth_application` | an administrator's browser session, CSRF-protected | no (administrators only) | data | none: provisioning-admin-only | *(documented, `config/routes.rb` provisioning comment)* |
| plugin settings form | the two advertised application uids, saved through Redmine's plugin settings by an administrator | no | data, resource-name | restrict administrator accounts | *(documented, `app/views/settings/_redmine_gtt_sync.html.erb` eligibility comment)* |
| issue content from the database (`read-contract`) | subject, description, notes, custom-field values, attachment file names and descriptions, category, version, project and user names, changeset comments | yes, by any state author | data | escape every text field before rendering | *(maintainer, 2026-12)* |
| issue geometry from the database | geometry written through `redmine_gtt`; serialized with RGeo | yes, by a user who may edit the issue | data, size | keep Redmine, redmine_gtt and RGeo up to date | *(documented, `lib/redmine_gtt_sync/geometry.rb` module comment)* |
| Redmine settings, roles, workflows, OAuth applications | configuration read on every request | no | data, resource-name | set host name and protocol correctly | *(maintainer, 2026-12)* |
| `assets/` folder and `public/plugin_assets/` (`asset-mirror`) | paths derived from the plugin location and the Redmine root, never from a request | no | resource-name | none: asset-mirror-best-effort | *(documented, `lib/redmine_gtt_sync/assets.rb` module comment)* |

Size, shape and rate: every address parameter must be one plain value and is
checked before a query uses it *(documented,
`app/controllers/gtt_sync_controller.rb` `SCALAR_PARAMS` comment)*. The plugin
sets no limit on the size of a request body: Rails parses the whole body of the
two write endpoints first, and only the web server or proxy in front bounds it
*(documented, README.md, Setup)*. The work a request causes grows with the
issues, journals, attachments and custom values in scope *(maintainer,
2026-12)*, and on the cross-project routes with the number of projects the user
may integrate with *(documented, `app/controllers/gtt_sync_controller.rb`
`gtt_sync_project_ids` comment)*. The bundles and the `known_ids` list have no
cap; a paged bundle is planned and gated on evidence *(documented, README.md,
Endpoints)*. A bundle is built in memory as a whole, so its time and
memory grow with the number of issues *(documented, README.md, Setup)*. The
issue batch is capped at 100 ids, the change feed at 200
entries per page and the time-entry list at 200 entries *(documented,
`app/controllers/gtt_sync_controller.rb` `ISSUE_DOCUMENTS_LIMIT` and
`TIME_ENTRIES_LIMIT` comments, `lib/redmine_gtt_sync/change_feed.rb`
`PAGE_LIMIT` comment)*.

Stateful postconditions: every read endpoint writes nothing. A time-entry
create is one `TimeEntry#save`; a validation failure answers 422 and writes
nothing *(documented, `app/controllers/gtt_sync_controller.rb`
`create_time_entry` comment)*. With an `Idempotency-Key` the entry and its key
are saved in one transaction, or neither is *(documented,
`app/models/gtt_sync_time_entry_key.rb` `save_with_entry` comment)*. A rejected location answers 422 and writes
nothing; an accepted one overwrites the previous point *(documented,
`lib/redmine_gtt_sync/user_locations.rb` `publish` comment)*.

Contract-dimension matrix (every required dimension appears once per in-scope
component family; two project-specific dimensions follow for the families
where they apply):

| Component | Dimension | Status | Conditions / boundary | Routes to | Provenance |
| --- | --- | --- | --- | --- | --- |
| capabilities-probe | numeric domain | N/A | no numeric input | §1.7 | *(documented, README.md, Endpoints)* |
| capabilities-probe | failure atomicity | N/A | read-only | §1.7 | *(documented, README.md, Endpoints)* |
| capabilities-probe | recursive/cyclic topology | N/A | fixed, flat payload | §1.7 | *(documented, `lib/redmine_gtt_sync/capabilities.rb` module comment)* |
| capabilities-probe | callback execution | N/A | no caller-supplied code | §1.7 | *(documented, `lib/redmine_gtt_sync/capabilities.rb` module comment)* |
| capabilities-probe | serialization/reconstruction | claimed | only public application uids, their redirect URIs and granted scopes are serialized; never a secret | §1.11 only-public-clients-advertised | *(documented, `lib/redmine_gtt_sync/capabilities.rb` `advertised_oauth_client_id` comment)* |
| capabilities-probe | reference lifecycle | claimed | a stored uid that no longer resolves to a public application advertises nothing | §1.11 only-public-clients-advertised | *(documented, `lib/redmine_gtt_sync/capabilities.rb` `advertised_oauth_client_id` comment)* |
| capabilities-probe | concurrency/reentrancy | N/A | stateless; reads settings per request | §1.7 | *(documented, `lib/redmine_gtt_sync/capabilities.rb` module comment)* |
| capabilities-probe | resource complexity | disclaimed | public and unauthenticated; no rate limit of its own | §1.12 rate-limiting | *(maintainer, 2026-12)* |
| integration-gate | numeric domain | N/A | permission checks only | §1.7 | *(documented, README.md, How it works)* |
| integration-gate | failure atomicity | claimed | a refused gate renders 401, 403 or 404 before any data is read for the response | §1.11 integration-gate-enforced | *(documented, `app/controllers/gtt_sync_controller.rb` `integration_allowed?` comment)* |
| integration-gate | recursive/cyclic topology | N/A | project trees are handled by Redmine's own scopes | §1.9 | *(documented, `app/controllers/gtt_sync_controller.rb` `project_bundle` comment)* |
| integration-gate | callback execution | N/A | no caller-supplied code | §1.7 | *(documented, README.md, How it works)* |
| integration-gate | serialization/reconstruction | N/A | no serialized state | §1.7 | *(documented, README.md, How it works)* |
| integration-gate | reference lifecycle | claimed | project ids are recomputed per request, so a revoked membership takes effect on the next request | §1.11 integration-gate-enforced | *(documented, `app/controllers/gtt_sync_controller.rb` `gtt_sync_project_ids` comment)* |
| integration-gate | concurrency/reentrancy | N/A | no shared mutable state | §1.7 | *(documented, `app/controllers/gtt_sync_controller.rb` `gtt_sync_project_ids` comment)* |
| integration-gate | resource complexity | N/A | a fixed number of permission queries per request; the cross-project routes load the ids of every project the user may integrate with | §1.7 | *(documented, `app/controllers/gtt_sync_controller.rb` `gtt_sync_project_ids` comment)* |
| integration-gate | x-authorization-delegation | claimed | every allow or deny decision is a call into Redmine's own permission methods | §1.11 runs-as-authenticated-user | *(documented, README.md, How it works)* |
| integration-gate | x-oauth-scope-narrowing | claimed | the gate passes through `User#allowed_to?`, which intersects token scopes; voided by a token that carries `admin` | §1.11 oauth-scope-ceiling | *(documented, `app/controllers/gtt_sync_controller.rb` `publish_location` comment)* |
| read-contract | numeric domain | claimed | batch at most 100 ids; feed page 200; ids must be positive integers | §1.11 request-caps | *(documented, `app/controllers/gtt_sync_controller.rb` `ISSUE_DOCUMENTS_LIMIT` comment, `lib/redmine_gtt_sync/change_feed.rb` `PAGE_LIMIT` comment)* |
| read-contract | failure atomicity | N/A | read-only | §1.7 | *(documented, README.md, Endpoints)* |
| read-contract | recursive/cyclic topology | claimed | relations and parent links are emitted as references by id, never followed; a cycle cannot recurse | §1.11 per-section-visibility | *(documented, `lib/redmine_gtt_sync/issue_document.rb` `parent_reference` comment)* |
| read-contract | callback execution | N/A | no caller-supplied code | §1.7 | *(documented, README.md, Development)* |
| read-contract | serialization/reconstruction | disclaimed | text fields are serialized as stored; no escaping or sanitization | §1.12 output-sanitization | *(maintainer, 2026-12)* |
| read-contract | reference lifecycle | disclaimed | a bundle and the `lock_version` it carries are a snapshot; the feed carries no deletions | §1.12 deletion-events | *(documented, README.md, Endpoints)* |
| read-contract | concurrency/reentrancy | claimed | under concurrent writes the change feed holds back what an open transaction may still commit, for up to 15 minutes, at the cost of at-least-once delivery; a longer transaction, or clocks that differ by more than ten seconds, can lose a change | §1.11 change-feed-at-least-once | *(documented, `lib/redmine_gtt_sync/change_feed.rb` module comment)* |
| read-contract | resource complexity | disclaimed | bundles and `known_ids` are not capped or paged | §1.12 response-size-bound | *(documented, README.md, Endpoints)* |
| read-contract | x-authorization-delegation | claimed | every section is filtered by Redmine's own visibility rule for the acting user | §1.11 per-section-visibility | *(documented, `lib/redmine_gtt_sync/issue_document.rb` module comment)* |
| read-contract | x-existence-disclosure | claimed | hidden ids are omitted or answered like missing ones | §1.11 no-existence-leak | *(documented, README.md, Endpoints)* |
| time-entries | numeric domain | claimed | list capped at 200 entries; totals over the whole filtered range; dates must be ISO 8601 | §1.11 request-caps | *(documented, `app/controllers/gtt_sync_controller.rb` `TIME_ENTRIES_LIMIT` comment)* |
| time-entries | failure atomicity | claimed | a create is one save, or one transaction with its `Idempotency-Key`; a validation failure writes nothing | §1.11 own-data-writes-and-reads | *(documented, `app/controllers/gtt_sync_controller.rb` `create_time_entry` comment; `app/models/gtt_sync_time_entry_key.rb` `save_with_entry` comment)* |
| time-entries | recursive/cyclic topology | N/A | flat records | §1.7 | *(documented, `lib/redmine_gtt_sync/time_entries.rb` module comment)* |
| time-entries | callback execution | N/A | no caller-supplied code | §1.7 | *(documented, `lib/redmine_gtt_sync/time_entries.rb` module comment)* |
| time-entries | serialization/reconstruction | claimed | the issue subject is emitted only when the reader may see the issue | §1.11 per-section-visibility | *(documented, `lib/redmine_gtt_sync/time_entries.rb` `entry_hash` comment)* |
| time-entries | reference lifecycle | claimed | an `Idempotency-Key` is kept for at least 90 days; when its entry was deleted, moved to another project or given to another user, a repeat answers 410 and logs nothing | §1.11 time-entry-repeat-safe | *(documented, README.md, Endpoints; `app/models/gtt_sync_time_entry_key.rb` `entry_in` comment)* |
| time-entries | concurrency/reentrancy | claimed | creates without an `Idempotency-Key` are independent *(maintainer, 2026-12)*; of several at the same time with one key, a unique index lets one log the time | §1.11 time-entry-repeat-safe | *(documented, `app/models/gtt_sync_time_entry_key.rb` `save_with_entry` comment)* |
| time-entries | resource complexity | disclaimed | no rate limit on creates | §1.12 rate-limiting | *(maintainer, 2026-12)* |
| user-locations | numeric domain | claimed | longitude in [-180, 180], latitude in [-90, 90], numeric only | §1.11 location-input-validated | *(documented, `lib/redmine_gtt_sync/user_locations.rb` `publish` comment)* |
| user-locations | failure atomicity | claimed | a rejected payload writes nothing; an accepted one overwrites point and timestamp together | §1.11 location-input-validated | *(documented, `lib/redmine_gtt_sync/user_locations.rb` `publish` comment)* |
| user-locations | recursive/cyclic topology | N/A | one Point, optionally inside one Feature | §1.7 | *(documented, `lib/redmine_gtt_sync/user_locations.rb` `extract_point` comment)* |
| user-locations | callback execution | N/A | no caller-supplied code | §1.7 | *(documented, `lib/redmine_gtt_sync/user_locations.rb` module comment)* |
| user-locations | serialization/reconstruction | disclaimed | stored coordinates are the client's claim; nothing proves the position | §1.12 location-authenticity | *(maintainer, 2026-12)* |
| user-locations | reference lifecycle | claimed | only the latest point is kept; no history | §1.11 location-no-history | *(documented, README.md, Endpoints)* |
| user-locations | concurrency/reentrancy | N/A | last write wins on one row | §1.7 | *(documented, `lib/redmine_gtt_sync/user_locations.rb` module comment)* |
| user-locations | resource complexity | disclaimed | no rate limit on publishing | §1.12 rate-limiting | *(maintainer, 2026-12)* |
| user-locations | x-authorization-delegation | claimed | publishing writes only the caller's row; reading needs `view_user_locations` | §1.11 own-data-writes-and-reads | *(documented, `app/controllers/gtt_sync_controller.rb` `publish_location` comment)* |
| oauth-setup | numeric domain | N/A | no numeric input | §1.7 | *(documented, `app/controllers/gtt_sync_settings_controller.rb` class comment)* |
| oauth-setup | failure atomicity | claimed | provisioning saves the application, then writes the selection; a failure that raises shows an error, but the application may already be saved, and a settings write that fails without raising (Redmine's `Setting.[]=` ignores the save result) still shows success with the application saved but not selected (`app/controllers/gtt_sync_settings_controller.rb:30`); repeating the set-up repairs both | §1.11 provisioning-admin-only | *(maintainer, 2026-12)* |
| oauth-setup | recursive/cyclic topology | N/A | flat records | §1.7 | *(documented, `lib/redmine_gtt_sync/oauth.rb` module comment)* |
| oauth-setup | callback execution | N/A | no caller-supplied code | §1.7 | *(documented, `lib/redmine_gtt_sync/oauth.rb` module comment)* |
| oauth-setup | serialization/reconstruction | claimed | the downloadable QGIS config carries no client secret and only the scopes the application grants | §1.11 only-public-clients-advertised | *(documented, `lib/redmine_gtt_sync/oauth.rb` `qgis_oauth2_config` comment)* |
| oauth-setup | reference lifecycle | disclaimed | the set-up button reconciles the managed application back to the plugin defaults, including its redirect list | §1.12 reconcile-preserves-custom-settings | *(documented, README.md, Setup)* |
| oauth-setup | concurrency/reentrancy | N/A | administrator action; serial repeats reconcile to the same state, but two concurrent selections are not isolated: both read and replace the whole settings hash, so the last write can restore the other key's old value | §1.7 | *(documented, `lib/redmine_gtt_sync/oauth.rb` `ensure_qtask_application` comment)* |
| oauth-setup | resource complexity | N/A | constant work | §1.7 | *(documented, `lib/redmine_gtt_sync/oauth.rb` module comment)* |
| asset-mirror | numeric domain | N/A | no numeric input | §1.7 | *(documented, `lib/redmine_gtt_sync/assets.rb` module comment)* |
| asset-mirror | failure atomicity | claimed | copies are staged, then the live folder is removed and the staged copy moved in; this swap is not atomic, so a failure after the removal leaves the assets missing until the next successful boot; any failure is logged and never stops the boot | §1.11 asset-mirror-best-effort | *(documented, `lib/redmine_gtt_sync/assets.rb` `copy` comment)* |
| asset-mirror | recursive/cyclic topology | N/A | the shipped `assets/` folder | §1.7 | *(documented, `lib/redmine_gtt_sync/assets.rb` module comment)* |
| asset-mirror | callback execution | N/A | no callbacks | §1.7 | *(documented, `lib/redmine_gtt_sync/assets.rb` module comment)* |
| asset-mirror | serialization/reconstruction | N/A | files are copied as they are | §1.7 | *(documented, `lib/redmine_gtt_sync/assets.rb` module comment)* |
| asset-mirror | reference lifecycle | claimed | a symlink is refreshed only when it points elsewhere | §1.11 asset-mirror-best-effort | *(documented, `lib/redmine_gtt_sync/assets.rb` `refresh_symlink` comment)* |
| asset-mirror | concurrency/reentrancy | claimed | concurrent boots stage into distinct random directories; a lost race heals on the next boot | §1.11 asset-mirror-best-effort | *(documented, `lib/redmine_gtt_sync/assets.rb` `copy` comment)* |
| asset-mirror | resource complexity | N/A | proportional to the shipped assets | §1.7 | *(documented, `lib/redmine_gtt_sync/assets.rb` module comment)* |

## 1.8 Assumptions and guarantees about outputs

The plugin's outputs are the clients' inputs. Default taint for every channel:
*output is exactly as untrusted as the input it derives from; no sanitization,
normalization, or encoding is performed* *(maintainer, 2026-12)*.

| Output channel | Component | Taint | Downstream must not assume | Provenance |
| --- | --- | --- | --- | --- |
| project and query bundles | `read-contract` | issue summaries, geometry, custom-field values, project names and boundaries, as stored; filtered for the acting user, whose id is in `user`; without a `query_id`, `projects_without_issues` names the other projects the user could load; `can_add_issues` tells where the user has the permission to add issues | that text fields are safe for HTML, Markdown or SQL; that the set is a consistent snapshot; that `editable: true` guarantees a write will succeed; that a project in `projects_without_issues` has no issues, rather than none this user may see | *(documented, `lib/redmine_gtt_sync/project_bundle.rb` `summary` comment, `lib/redmine_gtt_sync/query_bundle.rb` module comment; README.md, Endpoints)* |
| JSON-LD issue document and the batch form | `read-contract` | everything in the bundle plus journals, notes, history labels, relations, changesets and attachment metadata; private notes only for permitted readers | that the `@id` IRIs resolve from the client's network; that `filename` is safe as a local path; that `editable` is an authorization decision | *(documented, `lib/redmine_gtt_sync/issue_document.rb` `editable` comment)* |
| per-project editing schema | `read-contract` | trackers, those the user may create issues with (`creatable_trackers`), all statuses, visible custom-field definitions, assignable users and versions, writable field names of a new issue on the first tracker | that `writable` covers every tracker and status; that the schema authorizes anything | *(documented, `lib/redmine_gtt_sync/project_schema.rb` `writable_and_references` comment)* |
| change feed | `read-contract` | summaries plus geometry after a cursor; `known_ids` on request; the id of the acting user in `user` | exactly-once delivery; deletion events; ordering across feeds of different users | *(documented, `lib/redmine_gtt_sync/change_feed.rb` module comment)* |
| time-entry list and create response | `time-entries` | the caller's own entries; issue subject only when the issue is visible; for a repeated `Idempotency-Key`, the entry as it is now | that totals cover entries the role may not see | *(documented, `lib/redmine_gtt_sync/time_entries.rb` `entry_hash` comment)* |
| member location list | `user-locations` | latest point and `last_heard` of every active member with a point, the caller included; `last_heard` is null for a point set in the profile | that a point is a verified position; that `last_heard: null` means the person never shared a location | *(documented, `lib/redmine_gtt_sync/user_locations.rb` `location_hash` comment)* |
| capabilities probe | `capabilities-probe` | plugin, Redmine, Rails and `redmine_gtt` versions, feature flags, text formatting, OAuth endpoints, public client ids, their redirect URIs and granted scopes | that it is confidential; that a feature flag authorizes anything | *(documented, `lib/redmine_gtt_sync/capabilities.rb` `report` comment)* |
| Connect page and the downloadable QGIS config | `oauth-setup` | instance URL, public client id, granted scopes, a QGIS configuration with no secret | that the client id is a credential | *(documented, `lib/redmine_gtt_sync/oauth.rb` `qgis_oauth2_config` comment)* |
| error bodies | all | fixed messages; 422 bodies carry Redmine's validation messages; the provisioning error flash carries the exception message to the administrator | that error bodies are free of model details | *(maintainer, 2026-12)* |

Structural invariants that are guaranteed and promoted to §1.11: IRIs and
links always use the instance's configured origin
(`canonical-origin-not-request-host`); a confidential application's id never
appears (`only-public-clients-advertised`); a hidden issue or project is
never returned by a direct lookup or included in a batch, and a lookup never
answers with an error that differs from a missing one (`no-existence-leak`).
Bare reference ids are outside that invariant: see the property.

## 1.9 Assumptions about dependencies

The plugin has no gems of its own; it relies on what Redmine and
`redmine_gtt` bring *(documented, README.md, Requirements)*. The property
each is trusted for:

| Dependency | Relied on for | Violation triaged |
| --- | --- | --- |
| Redmine core (6.1 or higher, RedMica included) | API-key and OAuth authentication; `Project.visible`, `Issue.visible`, `IssueQuery.visible`, `TimeEntry.visible`; `User#allowed_to?` with token scopes; `safe_attribute_names`, `new_statuses_allowed_to`, `visible_custom_field_values`, `Journal#visible_details`, `Attachment#visible?`; CSRF protection on browser forms | upstream (`OUT-OF-MODEL: dependency-contract`) |
| Doorkeeper, as configured by Redmine | token issuance, PKCE, redirect URI matching, scope allowlists on applications | upstream |
| `redmine_gtt` | geometry columns on issues, projects and users; the GeoJSON write path | upstream |
| RGeo and its GeoJSON and WKT encoders | serializing stored geometry without crashing or allocating without bound | upstream |
| PostgreSQL with PostGIS, through ActiveRecord | parameter binding, transactional saves, geometry storage | upstream |
| Rails | routing, parameter parsing, HTML escaping in views, `send_data` | upstream |

Routing rule: a dependency failing its own documented contract while the
plugin uses it conformantly is `OUT-OF-MODEL: dependency-contract`, forwarded
upstream. The plugin misusing a dependency (calling a visibility method with
the wrong user, skipping a scope, building an unbound SQL string) is
in-model *(maintainer, 2026-12)*. There is no vendored third-party code.

## 1.10 Adversary model

The actor list assumes one Redmine instance run by one operator, with the
plugin installed and the REST web service on *(documented, README.md, Setup)*.

| Actor | In scope? | Capabilities held | Capabilities excluded | Goals | Provenance |
| --- | --- | --- | --- | --- | --- |
| Unauthenticated HTTP client | **yes** | any request to any route; reads the capabilities probe | holds no credential; cannot pass the gate unless the instance does not require sign-in and an administrator granted the integration permissions to Anonymous on a public project with the module enabled | reconnaissance; denial of service | *(documented, README.md, Endpoints)* |
| Authenticated user without integration access (no `use_gtt_sync`, or the module is off) | **yes** | valid API key or token; any request | none beyond Redmine's own grants | read issue data through the sync API that Redmine would refuse or that the operator did not open for integration | *(documented, README.md, How it works)* |
| Integration user (holds `use_gtt_sync` and `view_issues` in some projects) | **yes** | all contract endpoints for their projects; crafted ids, query ids, cursors, dates and bodies; large scopes | cannot act as another user; cannot change roles or settings | read other projects, private issues, private notes, others' time entries or locations; write for someone else; exhaust the server | *(documented, README.md, How it works)* |
| Holder of a narrow-scoped OAuth token (a client the user authorized, or a stolen token) | **yes** | the user's roles intersected with the token's scopes | cannot widen scopes; cannot use `admin` unless the application grants it | exceed the scopes, for example read issues with a token that lacks `view_issues`, or move the pin with a read-only token | *(documented, `app/controllers/gtt_sync_controller.rb` `publish_location` comment)* |
| State author (any Redmine user who writes issue content, with no sync credential) | **yes** | choose subjects, descriptions, notes, custom values, file names, category, version and project names | cannot call the sync API through this role alone | attack sync clients through the text and files they render | *(maintainer, 2026-12)* |
| On-path network observer | **yes** | read and modify traffic when the instance is served over `http` | cannot break TLS when the operator serves `https` | steal tokens and keys; read issue data | *(maintainer, 2026-12)* |
| Holder of `view_user_locations`, reading a project where they hold it, within the token's scopes | no | reads that project's members' latest points by design | (trusted for positions on that project by the operator's grant) | n/a; reading another project's locations, or reading without the permission or the scope, is the integration-user or narrow-scoped-token row and stays in scope | *(documented, README.md, Setup)* |
| Redmine administrator, operator and host | no | control settings, roles, OAuth applications, the database and the code; core lets an administrator act as another user through the API | (has already won) | n/a | *(maintainer, 2026-12)* |
| An OAuth client the user authorized, acting within the user's permissions and the token's scopes | no | holds the user's token by the user's choice | (trusted by the user for what the user and the token allow) | n/a; a client that exceeds the user's permissions or the token's scopes is the narrow-scoped-token row above and stays in scope | *(maintainer, 2026-12)* |

The co-tenant in this model is the user of another project on the same
instance: a report showing that a request authenticated for project A reads,
writes or learns the existence of project B's data without Redmine granting it
is `VALID` *(maintainer, 2026-12)*. This project is not distributed, so there is no
Byzantine participant.

## 1.11 Security properties the project provides

Each property states its conditions, violation symptom, tier, what voids it,
and provenance. Resource properties state a threshold.

- **`runs-as-authenticated-user`** (`integration-gate`, `read-contract`, `time-entries`, `user-locations`): every contract endpoint resolves data as the acting Redmine user (the authenticated user, or the anonymous user where §1.4 allows it), through Redmine's own visibility scopes and safe attributes, and passes that user explicitly to every shaping module; the plugin never reads or writes with elevated rights. *Violation symptom*: `x-privilege-escalation` (a response or write exceeds what Redmine grants the user). *Tier*: security-critical. *Voided by*: nothing in configuration. Search: `grep -rn "User.current" lib` finds no use inside the shaping modules except as a default argument of `TimeEntries`. *(documented, README.md, How it works)*
- **`integration-gate-enforced`** (`integration-gate`): every project-scoped route requires `use_gtt_sync` on a project with the `gtt_sync` module enabled; reading locations requires `use_gtt_sync` and `view_user_locations` on the project; publishing a location requires a signed-in user who holds `use_gtt_sync` on at least one project that enables the module (`lib/redmine_gtt_sync.rb:26`), and the Connect page requires the same or an administrator; the two provisioning routes require an administrator instead (`provisioning-admin-only`); the capabilities probe is public. *Violation symptom*: `x-auth-bypass`. *Tier*: security-critical. The contract routes answer JSON only, so a browser session never reaches them. *Voided by*: nothing; granting the permission to Non member or Anonymous is a supported operator choice that opens the gate on purpose (§1.6). *(documented, README.md, Setup)*
- **`issue-data-needs-view-issues`** (`integration-gate`, `read-contract`, `time-entries`): every endpoint that returns issue data also requires `view_issues`: a request scoped to one project answers 403 without it (`app/controllers/gtt_sync_controller.rb:610`), and the cross-project branches answer 200 with every project that lacks it left out of the project set. *Violation symptom*: `info-leak`. *Tier*: security-critical. *Voided by*: nothing. *(documented, `app/controllers/gtt_sync_controller.rb` `integration_allowed?` comment)*
- **`no-existence-leak`** (`read-contract`, `user-locations`): an issue or project the user may not see answers exactly like a missing one: 404 for a single id, omission from a batch, and 404 for a hidden project on every project-scoped route. *Violation symptom*: `info-leak` (existence oracle). *Tier*: security-critical. Bare reference ids are not covered: an issue document keeps the parent issue's id and history entries keep the bare id of a referenced record whose name the reader may not see, and a time entry keeps its issue's id without the subject, the same way Redmine core's own API renders them; a report built only on such an id is not an existence leak. *Voided by*: nothing; response timing is not covered (§1.12). *(documented, `lib/redmine_gtt_sync/issue_document.rb` `resolve_reference_name` comment; `lib/redmine_gtt_sync/time_entries.rb` `entry_hash` comment)* *(documented, README.md, Endpoints; `app/controllers/gtt_sync_controller.rb` `find_visible_project` comment)*
- **`subproject-gate-on-query-results`** (`read-contract`): issues that a saved query or a project with subprojects brings in are kept only when their own project passes `use_gtt_sync` (`app/controllers/gtt_sync_controller.rb:558`). *Violation symptom*: `x-auth-bypass` (an issue from a project without the module appears). *Tier*: security-critical. *Voided by*: nothing. *(documented, `app/controllers/gtt_sync_controller.rb` `project_bundle` comment)*
- **`private-notes-filtered`** (`read-contract`): a private note appears only for a reader with `view_private_notes` on the project or for its own author (`lib/redmine_gtt_sync/issue_document.rb:156`), matching Redmine core. *Violation symptom*: `info-leak`. *Tier*: security-critical. *Voided by*: nothing. *(documented, `lib/redmine_gtt_sync/issue_document.rb` `journals` comment)*
- **`per-section-visibility`** (`read-contract`, `time-entries`): every section of a document is filtered for the acting user by Redmine's own rule: journal details by `visible_details`, relations by the other issue's visibility (`lib/redmine_gtt_sync/issue_document.rb:289`), changesets by `view_changesets` on the project of their repository, attachments by `Attachment#visible?` (`lib/redmine_gtt_sync/issue_document.rb:325`), custom fields by `visible_custom_field_values`, history labels only by record name and only for visible projects (`lib/redmine_gtt_sync/issue_document.rb:268`), and a time entry's issue subject only for a visible issue. *Violation symptom*: `info-leak`. *Tier*: security-critical. *Voided by*: nothing. *(documented, `lib/redmine_gtt_sync/issue_document.rb` module comment)*
- **`oauth-scope-ceiling`** (`integration-gate`, `user-locations`): over OAuth, the token's scopes cap the user's role permissions: a token that lacks `use_gtt_sync`, or `view_issues` on a route with issue data, is refused with 403 before anything is looked up (`app/controllers/gtt_sync_controller.rb:429`), and a token without `use_gtt_sync` cannot move the caller's pin. *Violation symptom*: `x-scope-bypass`. *Tier*: security-critical. Condition: OAuth authentication; API keys and HTTP Basic carry no scopes (§1.12). *Voided by*: a token that carries the `admin` scope for an administrator account, because Redmine core then treats the user as an administrator and skips the scope check (§1.6). *(documented, `app/controllers/gtt_sync_controller.rb` `require_token_scopes` comment)*
- **`own-data-writes-and-reads`** (`time-entries`, `user-locations`): a created time entry always has the caller as author and user, and the issue and project of the path, whatever the body says (`app/controllers/gtt_sync_controller.rb:315`); an `Idempotency-Key` is looked up among the caller's own keys (`app/models/gtt_sync_time_entry_key.rb:28`) and answers only with an entry that still belongs to the caller (`app/models/gtt_sync_time_entry_key.rb:68`); the time-entry list returns only the caller's entries; a published location always lands on the caller's own row, with no id in the path. *Violation symptom*: `x-impersonation` (a write or read on another user's behalf). *Tier*: security-critical. *Voided by*: nothing. *(documented, README.md, Endpoints)*
- **`time-log-gated-by-core`** (`time-entries`): a create needs `Issue#time_loggable?` for the caller, which checks `log_time` and the closed-issue setting (`app/controllers/gtt_sync_controller.rb:292`), and assigns only Redmine's safe attributes. A repeat of a request that was logged already writes nothing and skips only the closed-issue check, because the issue may be closed since; the integration gate, the visibility of the issue and `log_time` still apply (`app/controllers/gtt_sync_controller.rb:455`). *Violation symptom*: `x-auth-bypass`. *Tier*: security-critical. *Voided by*: nothing. *(documented, `app/controllers/gtt_sync_controller.rb` `create_time_entry` and `repeated_time_entry?` comments)*
- **`time-entry-repeat-safe`** (`time-entries`): a time entry sent with an `Idempotency-Key` is logged at most once per user and key while the key is kept, at least 90 days (`app/models/gtt_sync_time_entry_key.rb:20`). The key and the entry are saved in one transaction (`app/models/gtt_sync_time_entry_key.rb:36`), and a unique index on user and key decides between requests that arrive together. A repeat is answered with the first entry, with 410 when that entry is gone, or with 422 when it asks for another entry or issue; none of these logs time. The comparison covers the six fields of Redmine's own time entries (`app/controllers/gtt_sync_controller.rb:474`), so a repeat that differs only in a field another plugin adds counts as the same. *Violation symptom*: `wrong-output` (time logged twice, or a repeat that hides an entry that was never logged). *Tier*: correctness-only. *Voided by*: a request without the header, or a key that was deleted after 90 days. Without the plugin's table a request with a key is refused with 503 and logs nothing. *(documented, README.md, Endpoints; `app/models/gtt_sync_time_entry_key.rb` `save_with_entry` comment)*
- **`location-no-history`** (`user-locations`): only the latest point and its timestamp are stored; each publish overwrites them, so no movement history is kept by the plugin. *Violation symptom*: `x-location-history-retained`. *Tier*: security-critical. *Voided by*: nothing in the plugin; database backups and Redmine's own logs are the operator's (§1.13). *(documented, `lib/redmine_gtt_sync/user_locations.rb` module comment)*
- **`location-input-validated`** (`user-locations`): only a GeoJSON Point, or a Feature wrapping one, with coordinates that are numbers or numeric strings (converted to floats before the range check, `lib/redmine_gtt_sync/user_locations.rb:107`) and in range is stored; anything else answers 422 and writes nothing (`lib/redmine_gtt_sync/user_locations.rb:68`). *Violation symptom*: `wrong-output` (malformed geometry stored). *Tier*: correctness-only. *Voided by*: nothing. *(documented, `lib/redmine_gtt_sync/user_locations.rb` `publish` comment)*
- **`request-caps`** (`read-contract`, `time-entries`): the issue batch accepts at most 100 raw tokens (`app/controllers/gtt_sync_controller.rb:78`), the change feed returns at most 200 entries per page (`lib/redmine_gtt_sync/change_feed.rb:28`), and the time-entry list at most 200 entries. Threshold: those three numbers per request; they count entries, not bytes, and the size of each issue document grows with its journals, attachments and custom values (§1.12 `response-size-bound`). *Violation symptom*: `unbounded-allocation`. *Tier*: security-critical. *Voided by*: nothing; the caps are constants (`app/controllers/gtt_sync_controller.rb:28`, `app/controllers/gtt_sync_controller.rb:32`, `lib/redmine_gtt_sync/change_feed.rb:28`) with no setting that changes them. The bundles and `known_ids` are not capped (§1.12). *(documented, `app/controllers/gtt_sync_controller.rb` `ISSUE_DOCUMENTS_LIMIT` comment)*
- **`strict-parameter-validation`** (`read-contract`, `time-entries`): an address parameter that is a list, an object or not a readable value, a malformed `ids`, `since`, `from`, `to`, `user_id` or numeric id, a malformed `Idempotency-Key`, and a time-entry body of the wrong shape answer 400 instead of being dropped or widened into a larger query (`lib/redmine_gtt_sync/request_params.rb:23`); a well-formed `project_id` or `query_id` that names nothing the user may see answers 404. A time-entry body of the wrong shape answers 422 instead when its `Idempotency-Key` was recorded before. *Violation symptom*: `wrong-output`. *Tier*: correctness-only. *Voided by*: nothing. *(documented, `app/controllers/gtt_sync_controller.rb` `issue_documents` comment and the comment before the repeat check in `create_time_entry`; README.md, Endpoints)*
- **`parameterized-queries`** (`integration-gate`, `read-contract`, `time-entries`, `user-locations`): every query the plugin itself builds binds its values; request parameters reach queries only as hash conditions, `find` and `find_by` keys or bound placeholders. The three SQL string fragments that interpolate are all in `ChangeFeed`: two in `page` (`lib/redmine_gtt_sync/change_feed.rb:185`, `lib/redmine_gtt_sync/change_feed.rb:188`), which interpolate only `Issue.table_name`, and one in `oldest_open_write` (`lib/redmine_gtt_sync/change_feed.rb:162`), which interpolates only a constant number; the cursor values are bound as named placeholders and the settle horizon as a positional one. SQL that Redmine core builds (visibility scopes, `Project.allowed_to`, `IssueQuery#statement` from a saved query's filters) is a §1.9 dependency contract, not this property. *Violation symptom*: `x-sql-injection`. *Tier*: security-critical. *Voided by*: nothing. Search: `grep -rn -A1 'where($' lib app` and `grep -rn 'where("' lib app` find only the change feed. *(maintainer, 2026-12)* A fourth fragment, which deletes expired keys, is a fixed string with a bound time (`app/models/gtt_sync_time_entry_key.rb:46`); `grep -rn "where('" lib app` finds only that one. *(documented, `app/models/gtt_sync_time_entry_key.rb` `save_with_entry` comment)*
- **`change-feed-at-least-once`** (`read-contract`): following `next_since` until `more` is false, from the `next_since` of a bundle or an earlier page, never skips a change whose transaction commits within 15 minutes of its start: the cursor is an `(updated_on, id)` pair compared strictly, rows younger than ten seconds are held back (`lib/redmine_gtt_sync/change_feed.rb:34`), and so is everything newer than the oldest transaction that is still writing (`lib/redmine_gtt_sync/change_feed.rb:149`). Entries may repeat. A plain time as cursor starts the feed one hour before it, which covers a client clock that is wrong by less than that. A change that Redmine makes without touching the issue's `updated_on`, and an issue that only becomes visible, are not entries. *Violation symptom*: `wrong-output` (a change is lost). *Tier*: correctness-only. *Voided by*: a transaction that stays open longer than 15 minutes, clocks that differ by more than ten seconds, or a server time zone with daylight saving time (§1.5). *(documented, README.md, Endpoints)*
- **`canonical-origin-not-request-host`** (`read-contract`, `capabilities-probe`, `oauth-setup`): every IRI, attachment link, diff link and advertised OAuth endpoint is built from Redmine's protocol and host-name settings (`lib/redmine_gtt_sync.rb:12`), never from the request's `Host` header, so a forged header cannot redirect a client's sign-in. *Violation symptom*: `x-host-header-injection`. *Tier*: security-critical. *Voided by*: nothing in the plugin; a wrong host-name setting is the operator's (§1.13). *(documented, `lib/redmine_gtt_sync.rb` `canonical_base_url` comment)*
- **`only-public-clients-advertised`** (`capabilities-probe`, `oauth-setup`): the probe, the Connect page and the downloadable config name only non-confidential OAuth applications (`lib/redmine_gtt_sync/capabilities.rb:109`) and never a client secret; a stored uid that no longer resolves to a public application advertises nothing. *Violation symptom*: `info-leak`. *Tier*: security-critical. *Voided by*: nothing. *(documented, `lib/redmine_gtt_sync/capabilities.rb` `advertised_oauth_client_id` comment)*
- **`provisioning-admin-only`** (`oauth-setup`): creating or reconciling an OAuth application requires an administrator (`app/controllers/gtt_sync_settings_controller.rb:7`) and a CSRF-protected POST; it only ever writes public applications and never touches a confidential application of the same name. *Violation symptom*: `x-auth-bypass` or `x-csrf`. *Tier*: security-critical. *Voided by*: nothing. *(documented, `config/routes.rb` provisioning comment)*
- **`editing-contract-delegated`** (`read-contract`): the `editable`, `writable`, `status_transitions`, `creatable_trackers`, `can_*` and `can_edit_project` values come from Redmine's own methods for the acting user, and the tests pin them to what Redmine enforces; `can_add_issues` in the bundle reflects the permission alone, and `creatable_trackers` in the schema also the trackers. *Violation symptom*: `wrong-output` (a client is offered an edit Redmine refuses, or hides one it allows). *Tier*: correctness-only, because Redmine enforces every write itself (§1.12). *Voided by*: nothing. *(documented, README.md, Endpoints)*
- **`asset-mirror-best-effort`** (`asset-mirror`): the mirror writes only under `public/plugin_assets` (the `redmine_gtt_sync` folder and a staging folder next to it, creating `public/plugin_assets` if missing), at paths derived from the plugin location and the Redmine root, and a failure is logged and never stops the boot (`lib/redmine_gtt_sync/assets.rb:37`); the copy swap is not atomic, so a failure after the live folder is removed leaves the assets missing until the next successful boot (`lib/redmine_gtt_sync/assets.rb:90`). *Violation symptom*: `crash` (boot fails) or `wrong-output`. *Tier*: correctness-only. *Voided by*: nothing. *(documented, `lib/redmine_gtt_sync/assets.rb` `mirror` comment)*

### Worked routing examples

De-identified from the backtest, to show the §1.1 algorithm in use.

| Reported | Sink | Attacker needs | Symptom | Routes to | Licensed by |
| --- | --- | --- | --- | --- | --- |
| A user without `view_private_notes` reads another member's private note in the issue document | `GET /gtt_sync/issues/:id` journals | an integration account | info-leak | `VALID` | `private-notes-filtered` |
| A saved query run through a parent project's bundle returns issues from a subproject that never enabled the module | `GET /gtt_sync/projects/:id/bundle` with `query_id` | an integration account in the parent | x-auth-bypass | `VALID` | `subproject-gate-on-query-results` |
| An unauthenticated request to the probe reveals the Redmine and Rails versions | `GET /gtt_sync/capabilities` | network reach | info-leak | `KNOWN-NON-FINDING` **(closed)** | `public-capabilities-probe` via `capabilities-confidentiality` |
| A dispatcher sees the home location a colleague once entered in their profile | `GET /gtt_sync/projects/:id/user_locations` | `view_user_locations` | info-leak, privacy | `BY-DESIGN: property-disclaimed` **(closed)** | `location-confidentiality-from-dispatchers` *(maintainer, 2026-12)* |

Row 4 is the one to read twice. The maintainer confirmed that holders of
`view_user_locations` may see a home location set in the profile, so the
report closes. Had the ruling been that a profile home location must not be
listed, the row would have moved to §1.11 and the same report would be
`VALID`.

## 1.12 Security properties the project does *not* provide

Tier is the worst impact of a report the disclaimer would close. Where a
disclaimer rests on the absence of a statement rather than a stated limit, the
Conditions cell says so; such a disclaimer never closes a security-critical
report on its own (§1.17 silence floor).

| ID | The plugin does not provide | Conditions / boundary | Tier | False friend? | Provenance |
| --- | --- | --- | --- | --- | --- |
| `write-authorization` | Any authorization of issue, note, attachment, geometry or boundary writes. Redmine core decides; the plugin only advertises what it would decide. | `read-contract`; stated: the server still enforces everything on write | security-critical | **yes**: `editable: true` and `writable` look like a grant and are advice | *(documented, README.md, Endpoints)* |
| `write-conflict-detection` | Detection of conflicting writes. The plugin advertises `lock_version`; Redmine core rejects a stale write. | `read-contract`; stated | correctness-only | **yes**: the `lock_version` in a bundle is a snapshot, not a lock | *(documented, `lib/redmine_gtt_sync/capabilities.rb` `geometry_only_patch` comment)* |
| `output-sanitization` | Escaping, sanitizing or normalizing any text field: subjects, descriptions, notes, names, custom values, file names, changeset comments. | `read-contract`, `time-entries`, `user-locations`; stated by the maintainer (Q7) | security-critical | no | *(maintainer, 2026-12)* |
| `response-size-bound` | A cap or paging on the project and query bundles and on `known_ids`, and any bound on the size of one issue document, which grows with its journals, attachments and custom values, or on the size of a request body (§1.7). | `read-contract`; stated for bundles: a paged bundle is planned and gated on evidence; absence-based for document size | security-critical | no | *(documented, README.md, Endpoints)* |
| `rate-limiting` | Rate limits or quotas per user, token, route or address, including on the public probe and on location publishing. | all families; stated by the maintainer (Q8) | security-critical | no | *(maintainer, 2026-12)* |
| `deletion-events` | Deletion events in the change feed. Clients reconcile with `known_ids`. | `read-contract`; stated | correctness-only | no | *(documented, README.md, Endpoints)* |
| `snapshot-consistency` | A consistent snapshot across one bundle, or between the bundle and later feed pages. | `read-contract`; stated by the maintainer (Q12) | correctness-only | no | *(maintainer, 2026-12)* |
| `location-confidentiality-from-dispatchers` | Hiding a member's latest point from a holder of `view_user_locations` on the same project, reading within the token's scopes. Reads of another project, or without the permission or the scope, stay covered by `integration-gate-enforced`, `oauth-scope-ceiling` and `no-existence-leak`. The list includes a point set as a home location in the profile, with `last_heard: null`. | `user-locations`; stated for published and profile points; profile points stated by the maintainer (Q10) | security-critical | **yes**: `last_heard: null` does not mean the person never shared a location | *(maintainer, 2026-12)* |
| `location-authenticity` | Any proof that a published point is where the person is. The server stores what the client sends. | `user-locations`; stated by the maintainer (Q10) | security-critical | **yes**: `last_heard` looks like a device fix time and is the server's receive time | *(maintainer, 2026-12)* |
| `api-key-scope-narrowing` | Scope narrowing for API keys and HTTP Basic. These carry the user's full role permissions on every endpoint. | `integration-gate`; stated: OAuth is recommended because tokens carry least-privilege scopes | security-critical | no | *(documented, README.md, Setup)* |
| `public-client-authentication` | Authentication of the client application. The managed applications are public PKCE clients with no secret; anyone can start a sign-in with the advertised client id. | `oauth-setup`, `capabilities-probe`; stated | security-critical | **yes**: the client id looks like a credential and is not one | *(documented, `lib/redmine_gtt_sync/oauth.rb` `advertisement` comment)* |
| `capabilities-confidentiality` | Confidentiality of the probe: versions, feature flags, text formatting, OAuth endpoints, public client ids, redirect URIs and scopes. | `capabilities-probe`; stated: a public feature-detection probe | correctness-only | no | *(documented, README.md, Endpoints; `lib/redmine_gtt_sync/capabilities.rb` `report` comment)* |
| `transport-security` | Confidentiality or integrity of requests and responses. TLS is the operator's. | all families; stated by the maintainer (Q14) | security-critical | no | *(maintainer, 2026-12)* |
| `timing-side-channels` | Equal response time for hidden and missing records. | `read-contract`; stated by the maintainer (Q4) | correctness-only | no | *(maintainer, 2026-12)* |
| `reconcile-preserves-custom-settings` | Keeping an administrator's custom redirect URIs or narrowed scopes on a managed application across a click on the set-up button. | `oauth-setup`; stated | correctness-only | no | *(documented, README.md, Setup)* |

Well-known attack classes for this category, each left to the integrator in
one sentence: **stored cross-site scripting and Markdown injection** through
issue text (clients escape every field); **path traversal** through attachment
file names (clients never use `filename` as a path); **bulk data scraping** by
an authorized integration user (rate-limit at the edge; the plugin answers
what Redmine grants); **token theft** over plain HTTP (serve `https`);
**phishing with the public client id** (Redmine's consent screen and the
user's judgement); **SQL injection** is covered by the
`parameterized-queries` property (§1.11).

## 1.13 Downstream responsibilities

What each integrator must do for §1.5 to §1.10 to hold. The Redmine operator:

- **Turn on the REST web service and serve Redmine over `https` only**, with
  the protocol and host-name settings matching the public URL, because the
  plugin builds every IRI and OAuth endpoint from them *(maintainer, 2026-12)*.
  (`serve-https-with-correct-origin`)
- **Grant `use_gtt_sync` deliberately**, and grant `view_user_locations` only
  to dispatcher-like member roles, never to Non member or Anonymous
  *(documented, README.md, Setup)*. (`grant-permissions-deliberately`)
- **Prefer OAuth over API keys** for clients *(documented, README.md,
  Setup)*, and keep the `admin` scope off the managed applications
  *(maintainer, 2026-12)*.
  (`prefer-oauth-least-privilege`)
- **Re-apply custom redirect URIs or scope changes** after clicking a set-up
  button again, because it resets the managed application to the plugin
  defaults *(documented, README.md, Setup)*. (`reapply-custom-oauth-settings`)
- **Click each set-up button you have used again after an update that adds a
  scope**, and let users sign in again, because applications and tokens keep
  the scopes they were created with *(documented, README.md, Setup)*.
  (`repeat-setup-for-new-scopes`)
- **Rate-limit and restrict the instance at the edge**: the plugin has no
  limits of its own, the probe is public and the bundles are not paged
  *(maintainer, 2026-12)*. (`rate-limit-at-the-edge`)
- **Restrict administrator accounts**: administrators provision OAuth
  applications, choose which ones the probe advertises and can act as other
  users through the API *(maintainer, 2026-12)*. (`restrict-administrator-accounts`)
- **Treat database backups and access logs as location data** once location
  publishing is in use: the plugin keeps only the latest point, but backups,
  query logs and request logs can keep older ones *(maintainer, 2026-12)*.
  (`protect-location-data-outside-the-plugin`)
- **Run the plugin's migrations** at installation and after an update: the
  location endpoints fail without them, and a time entry sent with an
  `Idempotency-Key` is refused *(documented, README.md, Installation)*. (`run-plugin-migrations`)
- **Keep Redmine, `redmine_gtt` and RGeo up to date**: geometry and
  permission rules come from them, and the plugin trusts their contracts
  (§1.9) *(maintainer, 2026-12)*. (`keep-dependencies-current`)

The client author (QTask, the Georeport app, any other client):

- **Escape every text field** before rendering it as HTML or Markdown, and
  never use an attachment `filename` as a local path *(maintainer, 2026-12)*.
  (`escape-every-text-field`)
- **Treat the editing contract as advice**: offer only what it allows, but
  expect Redmine to refuse a write, and handle a stale `lock_version`
  *(documented, README.md, Endpoints)*. (`treat-editing-contract-as-advice`)
- **Apply feed entries idempotently by issue id**, follow `more`, and
  reconcile deletions with `known_ids`, but remove nothing when `user` in the
  answer is not the account that signed in *(documented, README.md,
  Endpoints)*. (`apply-feed-idempotently`)
- **Send one `Idempotency-Key` per time entry** and repeat the same request with
  the same key when no answer came, but only where the probe reports
  `time_entry_idempotency_key` *(documented, README.md, Endpoints)*.
  (`send-one-key-per-time-entry`)
- **Request only the scopes the probe advertises** and use PKCE
  *(documented, `lib/redmine_gtt_sync/oauth.rb` `scope_status` comment)*, and
  store tokens as securely as the platform allows *(maintainer, 2026-12)*.
  (`request-advertised-scopes-with-pkce`)
- **Publish a location only with the user's consent** *(documented,
  README.md, Setup)*, and treat member locations as claims *(maintainer, 2026-12)*.
  (`treat-locations-as-claims`)

## 1.14 Known misuse patterns

- **Granting `view_user_locations` to Non member or Anonymous on a public
  project.** Looks like convenient dispatch; it publishes members' positions to
  anyone. Instead: a member role for dispatchers *(maintainer, 2026-12)*.
- **Rendering issue text from a bundle as HTML without escaping.** Looks safe
  because the data came from an authenticated API; any Redmine user who can
  write a subject or a note controls it. Instead: escape every field
  *(maintainer, 2026-12)*.
- **Treating `editable: true` as permission to skip error handling.** Looks
  like a grant; a workflow change or a stale `lock_version` still makes
  Redmine refuse the write. Instead: handle every refusal *(documented,
  README.md, Endpoints)*.
- **Using API keys for third-party clients.** Looks simpler; the key carries
  every permission the user has. Instead: OAuth with the advertised scopes
  *(documented, README.md, Setup)*.
- **Adding the `admin` scope to a managed application.** Looks like it helps
  administrators use QTask; it removes the scope ceiling for them. Instead:
  keep the plugin's scope list *(maintainer, 2026-12)*.
- **Serving Redmine over `http`, or with a host-name setting that differs from
  the public URL.** Looks like it works; tokens travel in clear, and clients
  get IRIs and sign-in URLs for the wrong origin. Instead: `https` and a
  correct host name *(maintainer, 2026-12)*.

## 1.15 Known non-findings (recurring false positives)

An exact match satisfies every field and the discharging claim. Conditions
describe what the code does, never how well the report was written.

| ID | Components | Symptom / attack class | What gets reported | Conditions for an exact match | Discharged by | Provenance |
| --- | --- | --- | --- | --- | --- | --- |
| `public-capabilities-probe` | `capabilities-probe` | info-leak | "unauthenticated endpoint discloses Redmine, Rails and plugin versions" or "sign-in requirement skipped" against `GET /gtt_sync/capabilities` | the endpoint is the probe and the report shows no issue, project or user data in the response | `capabilities-confidentiality` | *(documented, README.md, Endpoints; `lib/redmine_gtt_sync/capabilities.rb` `report` comment)* |
| `public-oauth-client-id` | `capabilities-probe`, `oauth-setup` | credential-leak | "OAuth client id exposed" on the probe, the Connect page or the downloaded QGIS config | the id belongs to a public application and the report shows no client secret or token | `public-client-authentication` | *(documented, `lib/redmine_gtt_sync/oauth.rb` `advertisement` comment)* |
| `location-update-columns` | `user-locations` | missing-validation | "`update_columns` skips model validations" in `publish` | the coordinates passed the shape and range checks before the write, and only the caller's row is written | `location-input-validated` | *(documented, `lib/redmine_gtt_sync/user_locations.rb` `publish` comment)* |
| `change-feed-sql-fragment` | `read-contract` | x-sql-injection | "string interpolation in a SQL `where` clause" in `ChangeFeed.page` | the report points at one of the two `where` strings in `ChangeFeed.page`; the interpolated value is `Issue.table_name`, the cursor values are bound as named placeholders and the settle horizon as a positional one | `parameterized-queries` | *(maintainer, 2026-12)* |

## 1.16 Conditions that would change this model

Revise this model when any of these happens:

- a new endpoint, or a write path for issues, geometry, notes, attachments or
  boundaries in this plugin (the planned bulk geometry write or OGC API
  Features, for example);
- paging or a cap on the bundles, which would move `response-size-bound` from
  §1.12 to §1.11;
- a change to the gate helpers, the permissions in `init.rb`, or the managed
  OAuth applications and their scopes;
- a new kind of personal data (location history, for example);
- a Redmine major version that changes visibility, `allowed_to?` or OAuth
  scope handling;
- a maintainer ruling that changes a claim, or a new open question in §1.18;
- any inbound report that cannot be routed cleanly to one §1.17 disposition.

Re-bind the model to each release; the version binding in §1.1 is the one
triage uses *(maintainer, 2026-12)*.

## 1.17 Triage dispositions

| Disposition | Meaning | Licensed by |
| --- | --- | --- |
| `VALID` | Violates a claimed §1.11 property via an in-scope adversary and input. | §1.11, §1.7, §1.10 |
| `VALID-HARDENING` | No §1.11 property violated, but a §1.14 misuse is easy enough to harden. Private; maintainer discretion; usually no CVE. | §1.14 |
| `OUT-OF-MODEL: trusted-input` | Requires attacker control of an operand marked trusted in §1.7 (Redmine settings, roles, OAuth applications, the asset paths). | §1.7 |
| `OUT-OF-MODEL: adversary-not-in-scope` | Requires an excluded capability (administrator, operator, host, a client the user authorized). | §1.10 |
| `OUT-OF-MODEL: unsupported-component` | Lands in out-of-scope code: Redmine core's write path and authentication, `redmine_gtt`, the clients, tests and CI. | §1.3 |
| `OUT-OF-MODEL: non-default-build` | Requires a §1.6 configuration marked unsupported. Non-default alone is insufficient. | §1.6 |
| `OUT-OF-MODEL: dependency-contract` | Root cause is a dependency failing its own contract while the plugin uses it conformantly. Forward upstream. | §1.9 |
| `BY-DESIGN: property-disclaimed` | Concerns a property §1.12 explicitly does not provide. | §1.12 |
| `KNOWN-NON-FINDING` | Matches a §1.15 entry exactly. | §1.15 |
| `MODEL-GAP` | Fits none of the above; triggers §1.16. | §1.16 |

**Precedence, first matching rule wins.** Multiple failed preconditions do not
create a `MODEL-GAP`; this order resolves them.

1. Exact §1.15 known non-finding: `KNOWN-NON-FINDING`.
2. Out-of-scope §1.3 component: `OUT-OF-MODEL: unsupported-component`.
3. Unsupported §1.6 configuration: `OUT-OF-MODEL: non-default-build`.
4. Conformant use of a dependency that broke its own §1.9 contract:
   `OUT-OF-MODEL: dependency-contract`.
5. Requires control of a §1.7 trusted operand: `OUT-OF-MODEL: trusted-input`.
6. Requires an excluded §1.10 capability:
   `OUT-OF-MODEL: adversary-not-in-scope`.
7. Concerns a §1.12 disclaimed property: `BY-DESIGN: property-disclaimed`.
8. Violates a §1.11 claimed property: `VALID`; otherwise an easy-to-prevent
   §1.14 misuse may be `VALID-HARDENING`.
9. No unique supported conclusion: `MODEL-GAP`, triggering §1.16.

**Closure constraint, all statuses.** Any disposition that closes a report
against the reporter (`OUT-OF-MODEL: *`, `BY-DESIGN: *`, `KNOWN-NON-FINDING`)
must be licensed by a **documented** or **maintainer** claim.

- An **inferred** licensing claim only escalates, under either policy.
- This model declares the `strict` policy, so an **assumption** also escalates
  only. Under `relaxed` it could provisionally close a low-blast-radius route,
  citing the open question behind it and re-opening on challenge.
- **Security-critical floor (both policies).** An **assumption** never
  licenses `KNOWN-NON-FINDING`, a security-critical `property-disclaimed`, or
  `dependency-contract`.
- **Silence floor (both policies).** A §1.12 disclaimer whose Conditions cell
  says "absence-based" never closes a security-critical report, a
  `KNOWN-NON-FINDING` or a `dependency-contract` route, even when its tag is
  **documented**. A disclaimer the maintainer confirmed in answer to a
  question is a stated exclusion, not an absence-based one, and its Conditions
  cell says so. In this revision only the document-size part of
  `response-size-bound` stays absence-based.
- `VALID` and `MODEL-GAP` are fail-safe and are not closes.

Record each outcome as `closed`, `provisional` or `escalated`. An escalated
finding keeps its disposition and goes to the maintainer; it is not a
`MODEL-GAP` *(maintainer, 2026-12)*.

## 1.18 Open questions for the maintainers

Not applicable: the maintainer answered all 20 questions of the first draft
in 2026-12, wave 1 with two changes and waves 2 to 4 by accepting every
proposed answer. The question texts, the answers and the rulings are recorded
in `docs/threat-model-questions.md`, and every claim they covered now carries
**maintainer** provenance dated 2026-12.

## 1.19 Machine-readable companions

The repository-root `threat-model.yaml` is a schema-v2 derived index bound to
the SHA-256 of this prose. Beside it, `threat-model.json` is a flat export of
the same model for consumers of the plugin's report schema. Authority order:
prose, then YAML, then JSON. Both companions are regenerated after every
prose change.

Known limits of the export at the plugin version used: the JSON schema has only
nine disposition labels, so `OUT-OF-MODEL: dependency-contract` has no JSON
value and a JSON-only consumer falls through to `model_gap`, which escalates;
the JSON folds **maintainer** into `documented` and **assumption** into
`inferred`, so it carries no triage policy and no disclaimed-property tiers;
and the exporter's `description`, trust-boundary text and trust-boundary
provenance were completed by hand after export, as the exporter asks. Triage reads the prose and the YAML,
never the JSON alone.

## Glossary

- **Threat model**: the written security contract between the plugin and the
  people who run it and build clients for it. Not a bug list.
- **Integrator**: the Redmine operator who installs the plugin, and the
  authors of clients that call it. The model tells them which risks they own.
- **Integration gate**: the `gtt_sync` module plus the `use_gtt_sync`
  permission, and `view_issues` for issue data.
- **State author**: any Redmine user who writes issue content; they never
  call the sync API, but their text reaches every client.
- **Scope ceiling**: over OAuth, a token's scopes cap what the user's roles
  allow; they never add a permission.
- **Triager**: whoever decides what an inbound report is. §1.17 gives the
  closed set of answers.
- **Disposition**: the single bucket a report lands in (§1.17).
- **Provenance tag**: who said so. Only **documented** and **maintainer**
  claims can close a report; **assumption** and **inferred** claims escalate
  under this model's `strict` policy.
- **Sink**: the exact place attacker data enters: a route, a parameter, a
  body field, a stored text field.
- **Disclaimed property**: something the plugin openly does not promise, so a
  report about it closes `BY-DESIGN`.
- **False friend**: a feature that looks like protection and is not
  (`editable: true`, `lock_version` in a bundle, `last_heard`, the public
  client id).
- **Absence-based disclaimer**: a disclaimer written because nothing promises
  the property; it cannot close a security-critical report on its own.
