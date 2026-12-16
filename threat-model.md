# Threat model: redmine_gtt_sync

## 1.1 Header

- **Project**: redmine_gtt_sync, version 0.5.0 (`init.rb` `version`),
  repository <https://github.com/karida-org/redmine_gtt_sync>. A Redmine
  plugin, licensed GPL-3.0-or-later.
- **Version binding**: commit `7ed1c5b04f3be5b67e33bf0fe16d8dfe3443b026` on
  `main` (2026-10-29). A report against version *N* is triaged against the
  model as it stood at *N*, not HEAD. Uncommitted work and unmerged branches
  are not modeled.
- **Date**: 2026-12-16.
- **Authors**: first draft produced for the maintainer (Daniel Kastl) with AI
  assistance, in draft-first mode: every claim is tagged, and the open
  questions wait in §1.18 for one batch of answers.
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
    the model.
- **Reporting cross-reference**: §1.11 (claimed-property) findings go to the
  maintainers privately, through GitHub private vulnerability reporting on
  this repository or by email as the organization's default security policy
  describes. §1.3 and §1.12 findings are closed by citing this document.
- **Status**: unratified draft. The open questions in §1.18 are proposed
  answers awaiting the maintainer. Any disposition that closes a report
  against the reporter must be licensed by a **documented** or **maintainer**
  claim; an **inferred** claim may escalate a report but never close it, and
  an **assumption** closes only what the triage policy below permits.
- **Triage policy**: `strict`. An **assumption** behaves like an **inferred**
  claim: it escalates and never closes.
- **Provenance legend**: *(documented, source)* = stated in the named
  maintainer-authored source (a `README.md` section, a doc comment or code
  comment in the source, a commit message); *(maintainer, YYYY-MM)* =
  confirmed by a maintainer in answer to a question from this process;
  *(assumption, QN)* = a conservative default the author applied, pending
  ratification through question `QN` in §1.18; *(inferred, QN)* = reasoned
  from code or absence of a feature, left open as question `QN`.
- **Glossary**: a short plain-language key is inlined at the end of this
  document (see "Glossary" after §1.19).
- **Confidence**: 177 documented / 0 maintainer / 5 inferred / 60 assumption. Counting rule: one tag per parenthesized provenance marker in the body (§1.2 onward, header excluded), table cells and bullets alike; the plugin validator counts the same way.
- **Backtest note**: routed a 25-item corpus (10 items with a real historical outcome, taken from this repository's security-relevant fix commits, 15 synthesized) in 14 clusters across all 7 in-scope component families. Dispositions: 10 `VALID`, 0 `VALID-HARDENING`, 1 `OUT-OF-MODEL: trusted-input`, 1 `OUT-OF-MODEL: adversary-not-in-scope`, 1 `OUT-OF-MODEL: unsupported-component`, 2 `OUT-OF-MODEL: non-default-build`, 1 `OUT-OF-MODEL: dependency-contract`, 5 `BY-DESIGN: property-disclaimed`, 3 `KNOWN-NON-FINDING`, 1 `MODEL-GAP`. Fail-safe figure: 0 of the 10 historically-fixed items routed to a closing disposition (all 10 `VALID`). Of the 15 synthesized items, 7 close outright under the `strict` policy; 7 escalate because their licensing claim is still an **assumption**, which is the expected state of a draft; and 1, a scanner report about the SQL fragment in the change feed, is a `MODEL-GAP` that Q9 resolves. The routing table stays producer-side in an ignored file, as the plugin's leave-out rule requires; only these aggregate figures are published.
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
*(documented, README.md, opening paragraph)*. Every endpoint runs as the
authenticated user, through Redmine's own visibility scopes and safe
attributes; the plugin is a query optimizer and response shaper, never a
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
  *(assumption, Q1)*.
- **Client author (integrator)**: QTask, the Georeport mobile app and any
  other client. They consume the payloads and must treat the editing
  contract as advice and the text as untrusted *(documented, README.md,
  Endpoints)*.

| Component family | Representative entry point | Touches outside the process? | In model? | Provenance |
| --- | --- | --- | --- | --- |
| `capabilities-probe` | `GttSyncController#capabilities` and `RedmineGttSync::Capabilities.report` | database reads (plugin settings, OAuth application records) | in | *(documented, README.md, Endpoints)* |
| `integration-gate` | the `gtt_sync` project module and its two permissions in `init.rb`, and the gate helpers `integration_allowed?`, `integration_allowed_globally?` and `module_allowed?` in `app/controllers/gtt_sync_controller.rb` | database reads | in | *(documented, README.md, How it works)* |
| `read-contract` | the bundle, query-bundle, issue, issue-batch, schema and change-feed actions, and the shaping modules `IssueDocument`, `ProjectBundle`, `QueryBundle`, `ProjectSchema`, `CustomFields`, `ReferenceOptions`, `ChangeFeed` and `Geometry` in `lib/redmine_gtt_sync/` | database reads | in | *(documented, README.md, Development)* |
| `time-entries` | `GttSyncController#time_entries` and `#create_time_entry`, `RedmineGttSync::TimeEntries` | database reads and inserts | in | *(documented, README.md, Endpoints)* |
| `user-locations` | `GttSyncController#publish_location` and `#user_locations`, `RedmineGttSync::UserLocations`, and the migration that adds `users.geom_updated_on` | database reads and updates, schema migration | in | *(documented, README.md, Endpoints)* |
| `oauth-setup` | `GttSyncSettingsController`, `RedmineGttSync::OAuth`, the settings partials, the Connect page `GttSyncConnectController` and its script | database writes (OAuth applications, plugin settings), HTML pages | in | *(documented, README.md, Setup)* |
| `asset-mirror` | `RedmineGttSync::Assets.mirror`, called at boot from `init.rb` | filesystem under `public/plugin_assets/` | in | *(documented, `lib/redmine_gtt_sync/assets.rb` module comment)* |
| `redmine-core` | Redmine's REST API for issue, note, attachment and project writes, `safe_attributes`, `lock_version` checks, API-key and OAuth authentication, Doorkeeper | network, database | out (see §1.3) | *(documented, README.md, How it works)* |
| `redmine-gtt` | geometry storage, the GeoJSON write path and the base geo API of `redmine_gtt` | database | out (see §1.3) | *(documented, README.md, opening paragraph)* |
| `clients` | QTask, the Georeport mobile app, QGIS, QField | user machines | out (see §1.3) | *(documented, README.md, opening paragraph)* |
| `tests-and-ci` | `test/`, `.github/`, `.rubocop.yml`, `.pre-commit-config.yaml`, `.pinact.yml` | n/a | out (see §1.3) | *(assumption, Q3)* |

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
  *(assumption, Q13)*.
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
  *(assumption, Q3)*.
- **Planned endpoints are not modeled.** The capabilities probe keeps flags
  for planned or dropped endpoints (OGC API Features, bulk geometry write,
  WFS-T) that report `false` until a route exists *(documented,
  `lib/redmine_gtt_sync/capabilities.rb` `CONTRACT_ROUTES` comment)*.
- **Threats not defended against**, each with a reason: a hostile Redmine
  administrator or host (already controls the database and the code); a
  hostile client application the user chose to authorize (it holds the user's
  token by the user's choice); side-channel observation of response timing;
  and attacks on the network between client and server, which the operator's
  TLS setup handles *(assumption, Q1)*.

## 1.4 Trust boundaries and data flow

Two kinds of request reach the plugin: unauthenticated requests (only the
capabilities probe answers them with data) and requests Redmine authenticated
with an API key or an OAuth token. A third, indirect source is every Redmine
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
credentials, and only when the REST web service setting is on *(inferred,
Q2)*. Every route keeps Rails' optional format suffix, so a request for a
non-JSON format (for example `.html`) is not an API request to Redmine and is
authenticated by the browser session instead, with no token scopes and with
Redmine's CSRF check on the two writes *(assumption, Q6)*. It becomes "integration
client for project P" only when U holds `use_gtt_sync` on P, which already
requires the `gtt_sync` module to be enabled on P *(documented,
`app/controllers/gtt_sync_controller.rb` `integration_allowed?` comment)*.
The routes with no project (publishing a location, the Connect page and the
cross-project branches) check `use_gtt_sync` globally: any role of U,
including the built-in Non member role, that holds the permission passes,
whether or not any project has the module enabled
(`app/controllers/gtt_sync_controller.rb:309`) *(assumption, Q2)*.
Issue data additionally requires `view_issues` on P *(documented,
`app/controllers/gtt_sync_controller.rb` `integration_allowed?` comment)*.
Over OAuth both checks go through `User#allowed_to?`, which intersects the
user's role permissions with the token's scopes *(documented,
`app/controllers/gtt_sync_controller.rb` `publish_location` comment)*. Issue content written by a
state author is never promoted: it stays untrusted all the way to the client
*(assumption, Q7)*.

Reachability precondition per component:

- `capabilities-probe`: reachable from any HTTP request, without credentials,
  even when the instance requires users to sign in (`app/controllers/gtt_sync_controller.rb:12`).
- `integration-gate`: reachable from any authenticated request to a contract
  endpoint.
- `read-contract`: reachable from an authenticated request that passed the
  gate for at least one project, or from issue content a state author wrote.
- `time-entries`: reachable from an authenticated request that passed the
  gate; the create path also needs `log_time` on the issue.
- `user-locations`: publishing is reachable from any signed-in user with
  `use_gtt_sync` in any role, Non member included; reading needs both
  `use_gtt_sync` and `view_user_locations` on the project.
- `oauth-setup`: provisioning is reachable only by an administrator; the
  Connect page by a signed-in user with `use_gtt_sync` in any role.
- `asset-mirror`: reachable only at boot; no request reaches it.

## 1.5 Assumptions about the environment

- **Runtime**: Redmine 6.1 or higher, Rails as bundled, Ruby as the Redmine
  release requires, PostgreSQL with PostGIS; CI runs Redmine 6.1 and 7.0
  against `postgis/postgis:18-3.6` *(documented, README.md, Requirements)*.
  The plugin refuses to load without `redmine_gtt` (`init.rb:44`)
  *(documented, README.md, Requirements)*.
- **Processes and threads**: Redmine's application server may run several
  processes and threads; the plugin keeps no cache of its own across
  requests, so every request reads the database afresh *(assumption, Q3)*.
- **Clock**: the change feed holds back rows younger than ten seconds and
  compares `updated_on` against the clock of the application server that
  answers the request, while `updated_on` was stamped by the writer's; a large
  clock difference between application servers could delay or reorder feed
  entries *(inferred, Q12)*.
- **Instance origin**: IRIs, attachment links and advertised OAuth endpoints
  are built from Redmine's own protocol and host-name settings, not from the
  request (`lib/redmine_gtt_sync.rb:12`) *(documented, `lib/redmine_gtt_sync.rb`
  `canonical_base_url` comment)*.
- **Filesystem**: at boot the plugin links or copies its `assets/` folder to
  `public/plugin_assets/redmine_gtt_sync` under the Redmine root
  *(documented, `lib/redmine_gtt_sync/assets.rb` module comment)*.

No-surprise side-effects inventory. These are negative claims about observed
behaviour of the plugin's own sources (`app/`, `lib/`, `config/`, `db/`,
`assets/` and `init.rb`, 27 files, all read). Redmine, Rails and the gems
named in §1.9 can do more on the plugin's behalf.

- **No child processes and no dynamic code loading.** A search of the
  shipped Ruby for `system(`, `spawn`, `exec(`, backticks, `Open3`,
  `IO.popen`, `eval`, `instance_eval`, `class_eval`, `send(` and
  `constantize` finds nothing outside comments *(assumption, Q3)*.
- **No outbound network requests.** No HTTP client is used; the plugin only
  answers requests *(assumption, Q3)*.
- **No environment reads.** No `ENV[` access *(assumption, Q3)*.
- **Database writes**: time entries through `TimeEntry#save`; the caller's
  `users.geom` and `users.geom_updated_on` through `update_columns`, which
  skips validations and callbacks on purpose (`lib/redmine_gtt_sync/user_locations.rb:74`);
  Doorkeeper application records and the plugin settings, by administrators
  only; one migration that adds `users.geom_updated_on` *(documented,
  `lib/redmine_gtt_sync/user_locations.rb` `publish` comment)*.
- **Filesystem writes**: only the asset mirror at boot, which may remove and
  re-create `public/plugin_assets/redmine_gtt_sync` and stages copies next
  to it (`lib/redmine_gtt_sync/assets.rb:85`) *(documented,
  `lib/redmine_gtt_sync/assets.rb` `copy` comment)*.
- **Logs**: a warning when a history label cannot be resolved and when the
  asset mirror fails *(assumption, Q3)*.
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
| Redmine setting "Enable REST web service" | off in a fresh Redmine | required for API-key and OAuth authentication on every contract endpoint; when off, requests are treated as the anonymous user | required | *(inferred, Q2)* |
| `gtt_sync` project module | off per project | gates every contract endpoint for that project | supported | *(documented, README.md, Setup)* |
| `use_gtt_sync` permission | not granted | gates every contract endpoint; may be granted to any role, including Non member and Anonymous, for public integration (`init.rb:57`) | supported, including Non member and Anonymous | *(documented, `init.rb` project_module comment)* |
| `view_user_locations` permission | not granted | lets a role read the latest location of every active project member | supported for dispatcher-like member roles | *(documented, README.md, Setup)* |
| `view_user_locations` granted to Non member or Anonymous | not granted | would expose member locations to non-members or to anyone on a public project | unsupported | *(assumption, Q2)* |
| Advertised desktop and mobile OAuth applications (`oauth_application_uid`, `oauth_mobile_application_uid`) | empty: no client id advertised | only public applications are advertised; a stale or confidential uid advertises nothing | supported | *(documented, `lib/redmine_gtt_sync/capabilities.rb` `advertised_oauth_client_id` comment)* |
| Scope allowlist of a managed OAuth application | the plugin's `SCOPES` list (`lib/redmine_gtt_sync/oauth.rb:40`) | an administrator may narrow it; the probe then advertises only the granted scopes | supported | *(documented, `lib/redmine_gtt_sync/oauth.rb` `scope_status` comment)* |
| The `admin` scope added to a managed application | not present | a token carrying `admin` makes an administrator act as one, so token scopes no longer narrow access (Redmine core `User#admin?`) | unsupported | *(assumption, Q6)* |
| Extra redirect URIs on a managed application | the plugin's loopback or custom-scheme URI | advertised as stored; reset by the next click on the set-up button | supported | *(documented, README.md, Setup)* |
| API-key authentication | allowed on every endpoint | carries the user's full role permissions; no scope narrowing | supported; OAuth recommended | *(documented, README.md, Setup)* |
| Redmine protocol setting | `http` in a fresh Redmine | IRIs and advertised OAuth endpoints use it; `http` sends tokens and data in clear | `https` required in production | *(assumption, Q14)* |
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
| every contract route | HTTP Basic credentials (user name and secret, or an API key as the user name), resolved by Redmine core | yes | x-identity | none: integration-gate-enforced | *(assumption, Q6)* |
| every route, with a non-JSON format suffix | browser session or remember-me cookie, resolved by Redmine core because the request is then not an API request; no token scopes apply | yes | x-identity | none: integration-gate-enforced | *(assumption, Q6)* |
| every contract route | OAuth token scopes, attached by Redmine core | yes, by the token holder within what the application allows | x-identity | none: oauth-scope-ceiling | *(documented, `app/controllers/gtt_sync_controller.rb` `publish_location` comment)* |
| `GET /gtt_sync/capabilities` (`capabilities-probe`) | request line and headers; nothing is read from the request | yes | data, rate | rate-limit and restrict the instance at the edge | *(documented, README.md, Endpoints)* |
| `GET /gtt_sync/projects/:id/bundle` (`read-contract`) | `:id`, a project identifier or numeric id, resolved inside `Project.visible` (`app/controllers/gtt_sync_controller.rb:479`) | yes | data, resource-name | none: no-existence-leak | *(documented, `app/controllers/gtt_sync_controller.rb` `find_visible_project` comment)* |
| project bundle and `GET /gtt_sync/bundle` | `query_id`, resolved inside `IssueQuery.visible`; the result is filtered per project by `use_gtt_sync` (`app/controllers/gtt_sync_controller.rb:118`) | yes | data, resource-name | none: subproject-gate-on-query-results | *(documented, `app/controllers/gtt_sync_controller.rb` `project_bundle` comment)* |
| project bundle and `GET /gtt_sync/bundle` | the number of issues in scope; no cap and no paging | yes, by an integration user | size | rate-limit and restrict the instance at the edge | *(documented, README.md, Endpoints)* |
| `GET /gtt_sync/issues/:id` | `:id`, resolved inside `Issue.visible`; hidden or missing answers 404 | yes | data, resource-name | none: no-existence-leak | *(documented, README.md, Endpoints)* |
| `GET /gtt_sync/issues` | `ids`: comma-separated positive integers, at most 100 raw tokens, malformed tokens answer 400 (`app/controllers/gtt_sync_controller.rb:70`) | yes | data, size | none: request-caps | *(documented, `app/controllers/gtt_sync_controller.rb` `issue_documents` comment)* |
| `GET /gtt_sync/projects/:id/schema` | `:id` as for the bundle | yes | data, resource-name | none: no-existence-leak | *(documented, README.md, Endpoints)* |
| `GET /gtt_sync/changes` | `since`: a feed token or an ISO 8601 time, malformed answers 400 (`lib/redmine_gtt_sync/change_feed.rb:41`) | yes | data, serialized-state | none: strict-parameter-validation | *(documented, `lib/redmine_gtt_sync/change_feed.rb` `parse_cursor` comment)* |
| `GET /gtt_sync/changes` | `project_id` and `known_ids`; `known_ids` is on only for `1` or `true` and returns every id in scope | yes | data, size | rate-limit and restrict the instance at the edge | *(documented, `app/controllers/gtt_sync_controller.rb` `changes` comment)* |
| `GET /gtt_sync/time_entries` (`time-entries`) | `user_id` other than `me` or the caller's own id answers 400 (`app/controllers/gtt_sync_controller.rb:213`) | yes | data, x-identity | none: own-data-writes-and-reads | *(documented, README.md, Endpoints)* |
| `GET /gtt_sync/time_entries` | `from`, `to` as ISO dates, malformed answers 400; `project_id`; `issue_id` passed to an ActiveRecord condition | yes | data | none: strict-parameter-validation | *(documented, `app/controllers/gtt_sync_controller.rb` `parse_iso_date` comment)* |
| `POST /gtt_sync/issues/:id/time_entries` | `:id` inside `Issue.visible`; body attributes through `safe_attributes` after removing `user_id`, `issue_id`, `project_id` and `id` (`app/controllers/gtt_sync_controller.rb:274`) | yes | data, x-identity | none: own-data-writes-and-reads | *(documented, `app/controllers/gtt_sync_controller.rb` `create_time_entry` comment)* |
| `POST /gtt_sync/users/me/location` (`user-locations`) | `location` or `geojson`: a GeoJSON Point or a Feature wrapping one; coordinates numeric and in range (`lib/redmine_gtt_sync/user_locations.rb:111`) | yes | data, serialized-state | none: location-input-validated | *(documented, `lib/redmine_gtt_sync/user_locations.rb` `publish` comment)* |
| `POST /gtt_sync/users/me/location` | publish rate; every request overwrites the point | yes | rate | rate-limit and restrict the instance at the edge | *(assumption, Q8)* |
| `POST /gtt_sync/users/me/location` | the coordinates themselves: whatever the client claims | yes | data | treat published locations as claims | *(assumption, Q10)* |
| `GET /gtt_sync/projects/:id/user_locations` | `:id` inside `Project.visible`; `view_user_locations` on that project (`app/controllers/gtt_sync_controller.rb:340`) | yes | data, resource-name | none: integration-gate-enforced | *(documented, `app/controllers/gtt_sync_controller.rb` `user_locations` comment)* |
| `GET /gtt_sync/connect` and `GET /gtt_sync/connect/qgis_config` (`oauth-setup`) | a browser session of a logged-in user with `use_gtt_sync` somewhere | yes | data | none: integration-gate-enforced | *(documented, `app/controllers/gtt_sync_connect_controller.rb` class comment)* |
| `POST /gtt_sync/oauth_application` and `POST /gtt_sync/mobile_oauth_application` | an administrator's browser session, CSRF-protected | no (administrators only) | data | none: provisioning-admin-only | *(documented, `config/routes.rb` provisioning comment)* |
| plugin settings form | the two advertised application uids, saved through Redmine's plugin settings by an administrator | no | data, resource-name | restrict administrator accounts | *(documented, `app/views/settings/_redmine_gtt_sync.html.erb` eligibility comment)* |
| issue content from the database (`read-contract`) | subject, description, notes, custom-field values, attachment file names and descriptions, category, version, project and user names, changeset comments | yes, by any state author | data | escape every text field before rendering | *(assumption, Q7)* |
| issue geometry from the database | geometry written through `redmine_gtt`; serialized with RGeo | yes, by a user who may edit the issue | data, size | keep Redmine, redmine_gtt and RGeo up to date | *(documented, `lib/redmine_gtt_sync/geometry.rb` module comment)* |
| Redmine settings, roles, workflows, OAuth applications | configuration read on every request | no | data, resource-name | set host name and protocol correctly | *(assumption, Q14)* |
| `assets/` folder and `public/plugin_assets/` (`asset-mirror`) | paths derived from the plugin location and the Redmine root, never from a request | no | resource-name | none: asset-mirror-best-effort | *(documented, `lib/redmine_gtt_sync/assets.rb` module comment)* |

Size, shape and rate: request parameters are small and validated where the
table says so; the work a request causes grows with the issues, journals,
attachments and custom values in scope, and with nothing else the client
controls *(assumption, Q12)*. The bundles and the `known_ids` list have no
cap; a paged bundle is planned and gated on evidence *(documented, README.md,
Endpoints)*. The issue batch is capped at 100 ids, the change feed at 200
entries per page and the time-entry list at 200 entries *(documented,
`app/controllers/gtt_sync_controller.rb` `ISSUE_DOCUMENTS_LIMIT` and
`TIME_ENTRIES_LIMIT` comments, `lib/redmine_gtt_sync/change_feed.rb`
`PAGE_LIMIT` comment)*.

Stateful postconditions: every read endpoint writes nothing. A time-entry
create is one `TimeEntry#save`; a validation failure answers 422 and writes
nothing *(documented, `app/controllers/gtt_sync_controller.rb`
`create_time_entry` comment)*. A rejected location answers 422 and writes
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
| capabilities-probe | resource complexity | disclaimed | public and unauthenticated; no rate limit of its own | §1.12 rate-limiting | *(assumption, Q8)* |
| integration-gate | numeric domain | N/A | permission checks only | §1.7 | *(documented, README.md, How it works)* |
| integration-gate | failure atomicity | claimed | a refused gate renders 403 or 404 before any data is read for the response | §1.11 integration-gate-enforced | *(documented, `app/controllers/gtt_sync_controller.rb` `integration_allowed?` comment)* |
| integration-gate | recursive/cyclic topology | N/A | project trees are handled by Redmine's own scopes | §1.9 | *(documented, `app/controllers/gtt_sync_controller.rb` `project_bundle` comment)* |
| integration-gate | callback execution | N/A | no caller-supplied code | §1.7 | *(documented, README.md, How it works)* |
| integration-gate | serialization/reconstruction | N/A | no serialized state | §1.7 | *(documented, README.md, How it works)* |
| integration-gate | reference lifecycle | claimed | project ids are recomputed per request, so a revoked membership takes effect on the next request | §1.11 integration-gate-enforced | *(documented, `app/controllers/gtt_sync_controller.rb` `gtt_sync_project_ids` comment)* |
| integration-gate | concurrency/reentrancy | N/A | no shared mutable state | §1.7 | *(documented, `app/controllers/gtt_sync_controller.rb` `gtt_sync_project_ids` comment)* |
| integration-gate | resource complexity | N/A | a fixed number of permission queries per request | §1.7 | *(assumption, Q12)* |
| integration-gate | x-authorization-delegation | claimed | every allow or deny decision is a call into Redmine's own permission methods | §1.11 runs-as-authenticated-user | *(documented, README.md, How it works)* |
| integration-gate | x-oauth-scope-narrowing | claimed | the gate passes through `User#allowed_to?`, which intersects token scopes; voided by a token that carries `admin` | §1.11 oauth-scope-ceiling | *(documented, `app/controllers/gtt_sync_controller.rb` `publish_location` comment)* |
| read-contract | numeric domain | claimed | batch at most 100 ids; feed page 200; ids must be positive integers | §1.11 request-caps | *(documented, `app/controllers/gtt_sync_controller.rb` `ISSUE_DOCUMENTS_LIMIT` comment, `lib/redmine_gtt_sync/change_feed.rb` `PAGE_LIMIT` comment)* |
| read-contract | failure atomicity | N/A | read-only | §1.7 | *(documented, README.md, Endpoints)* |
| read-contract | recursive/cyclic topology | claimed | relations and parent links are emitted as references by id, never followed; a cycle cannot recurse | §1.11 per-section-visibility | *(documented, `lib/redmine_gtt_sync/issue_document.rb` `parent_reference` comment)* |
| read-contract | callback execution | N/A | no caller-supplied code | §1.7 | *(documented, README.md, Development)* |
| read-contract | serialization/reconstruction | disclaimed | text fields are serialized as stored; no escaping or sanitization | §1.12 output-sanitization | *(assumption, Q7)* |
| read-contract | reference lifecycle | disclaimed | a bundle and the `lock_version` it carries are a snapshot; the feed carries no deletions | §1.12 deletion-events | *(documented, README.md, Endpoints)* |
| read-contract | concurrency/reentrancy | claimed | the change feed never loses a change under concurrent writes, at the cost of at-least-once delivery | §1.11 change-feed-at-least-once | *(documented, `lib/redmine_gtt_sync/change_feed.rb` module comment)* |
| read-contract | resource complexity | disclaimed | bundles and `known_ids` are not capped or paged | §1.12 response-size-bound | *(documented, README.md, Endpoints)* |
| read-contract | x-authorization-delegation | claimed | every section is filtered by Redmine's own visibility rule for the acting user | §1.11 per-section-visibility | *(documented, `lib/redmine_gtt_sync/issue_document.rb` module comment)* |
| read-contract | x-existence-disclosure | claimed | hidden ids are omitted or answered like missing ones | §1.11 no-existence-leak | *(documented, README.md, Endpoints)* |
| time-entries | numeric domain | claimed | list capped at 200 entries; totals over the whole filtered range; dates must be ISO 8601 | §1.11 request-caps | *(documented, `app/controllers/gtt_sync_controller.rb` `TIME_ENTRIES_LIMIT` comment)* |
| time-entries | failure atomicity | claimed | a create is one save; a validation failure writes nothing | §1.11 own-data-writes-and-reads | *(documented, `app/controllers/gtt_sync_controller.rb` `create_time_entry` comment)* |
| time-entries | recursive/cyclic topology | N/A | flat records | §1.7 | *(documented, `lib/redmine_gtt_sync/time_entries.rb` module comment)* |
| time-entries | callback execution | N/A | no caller-supplied code | §1.7 | *(documented, `lib/redmine_gtt_sync/time_entries.rb` module comment)* |
| time-entries | serialization/reconstruction | claimed | the issue subject is emitted only when the reader may see the issue | §1.11 per-section-visibility | *(documented, `lib/redmine_gtt_sync/time_entries.rb` `entry_hash` comment)* |
| time-entries | reference lifecycle | N/A | no handles | §1.7 | *(documented, `lib/redmine_gtt_sync/time_entries.rb` module comment)* |
| time-entries | concurrency/reentrancy | N/A | each create is independent | §1.7 | *(assumption, Q12)* |
| time-entries | resource complexity | disclaimed | no rate limit on creates | §1.12 rate-limiting | *(assumption, Q8)* |
| user-locations | numeric domain | claimed | longitude in [-180, 180], latitude in [-90, 90], numeric only | §1.11 location-input-validated | *(documented, `lib/redmine_gtt_sync/user_locations.rb` `publish` comment)* |
| user-locations | failure atomicity | claimed | a rejected payload writes nothing; an accepted one overwrites point and timestamp together | §1.11 location-input-validated | *(documented, `lib/redmine_gtt_sync/user_locations.rb` `publish` comment)* |
| user-locations | recursive/cyclic topology | N/A | one Point, optionally inside one Feature | §1.7 | *(documented, `lib/redmine_gtt_sync/user_locations.rb` `extract_point` comment)* |
| user-locations | callback execution | N/A | no caller-supplied code | §1.7 | *(documented, `lib/redmine_gtt_sync/user_locations.rb` module comment)* |
| user-locations | serialization/reconstruction | disclaimed | stored coordinates are the client's claim; nothing proves the position | §1.12 location-authenticity | *(assumption, Q10)* |
| user-locations | reference lifecycle | claimed | only the latest point is kept; no history | §1.11 location-no-history | *(documented, README.md, Endpoints)* |
| user-locations | concurrency/reentrancy | N/A | last write wins on one row | §1.7 | *(documented, `lib/redmine_gtt_sync/user_locations.rb` module comment)* |
| user-locations | resource complexity | disclaimed | no rate limit on publishing | §1.12 rate-limiting | *(assumption, Q8)* |
| user-locations | x-authorization-delegation | claimed | publishing writes only the caller's row; reading needs `view_user_locations` | §1.11 own-data-writes-and-reads | *(documented, `app/controllers/gtt_sync_controller.rb` `publish_location` comment)* |
| oauth-setup | numeric domain | N/A | no numeric input | §1.7 | *(documented, `app/controllers/gtt_sync_settings_controller.rb` class comment)* |
| oauth-setup | failure atomicity | claimed | provisioning saves the application, then selects it; a failure shows an error and leaves the settings unchanged, though the application may already be saved when only the settings write fails (`app/controllers/gtt_sync_settings_controller.rb:35`) | §1.11 provisioning-admin-only | *(inferred, Q3)* |
| oauth-setup | recursive/cyclic topology | N/A | flat records | §1.7 | *(documented, `lib/redmine_gtt_sync/oauth.rb` module comment)* |
| oauth-setup | callback execution | N/A | no caller-supplied code | §1.7 | *(documented, `lib/redmine_gtt_sync/oauth.rb` module comment)* |
| oauth-setup | serialization/reconstruction | claimed | the downloadable QGIS config carries no client secret and only the scopes the application grants | §1.11 only-public-clients-advertised | *(documented, `lib/redmine_gtt_sync/oauth.rb` `qgis_oauth2_config` comment)* |
| oauth-setup | reference lifecycle | disclaimed | the set-up button reconciles the managed application back to the plugin defaults, including its redirect list | §1.12 reconcile-preserves-custom-settings | *(documented, README.md, Setup)* |
| oauth-setup | concurrency/reentrancy | N/A | administrator action, idempotent | §1.7 | *(documented, `lib/redmine_gtt_sync/oauth.rb` `ensure_qtask_application` comment)* |
| oauth-setup | resource complexity | N/A | constant work | §1.7 | *(documented, `lib/redmine_gtt_sync/oauth.rb` module comment)* |
| asset-mirror | numeric domain | N/A | no numeric input | §1.7 | *(documented, `lib/redmine_gtt_sync/assets.rb` module comment)* |
| asset-mirror | failure atomicity | claimed | copies are staged and swapped in; any failure is logged and never stops the boot | §1.11 asset-mirror-best-effort | *(documented, `lib/redmine_gtt_sync/assets.rb` `copy` comment)* |
| asset-mirror | recursive/cyclic topology | N/A | the shipped `assets/` folder | §1.7 | *(documented, `lib/redmine_gtt_sync/assets.rb` module comment)* |
| asset-mirror | callback execution | N/A | no callbacks | §1.7 | *(documented, `lib/redmine_gtt_sync/assets.rb` module comment)* |
| asset-mirror | serialization/reconstruction | N/A | files are copied as they are | §1.7 | *(documented, `lib/redmine_gtt_sync/assets.rb` module comment)* |
| asset-mirror | reference lifecycle | claimed | a symlink is refreshed only when it points elsewhere | §1.11 asset-mirror-best-effort | *(documented, `lib/redmine_gtt_sync/assets.rb` `refresh_symlink` comment)* |
| asset-mirror | concurrency/reentrancy | claimed | concurrent boots stage into distinct random directories; a lost race heals on the next boot | §1.11 asset-mirror-best-effort | *(documented, `lib/redmine_gtt_sync/assets.rb` `copy` comment)* |
| asset-mirror | resource complexity | N/A | proportional to the shipped assets | §1.7 | *(documented, `lib/redmine_gtt_sync/assets.rb` module comment)* |

## 1.8 Assumptions and guarantees about outputs

The plugin's outputs are the clients' inputs. Default taint for every channel:
*output is exactly as untrusted as the input it derives from; no sanitization,
normalization, or encoding is performed* *(assumption, Q7)*.

| Output channel | Component | Taint | Downstream must not assume | Provenance |
| --- | --- | --- | --- | --- |
| project and query bundles | `read-contract` | issue summaries, geometry, custom-field values, project names and boundaries, as stored; filtered for the acting user | that text fields are safe for HTML, Markdown or SQL; that the set is a consistent snapshot; that `editable: true` guarantees a write will succeed | *(documented, `lib/redmine_gtt_sync/project_bundle.rb` `summary` comment)* |
| JSON-LD issue document and the batch form | `read-contract` | everything in the bundle plus journals, notes, history labels, relations, changesets and attachment metadata; private notes only for permitted readers | that the `@id` IRIs resolve from the client's network; that `filename` is safe as a local path; that `editable` is an authorization decision | *(documented, `lib/redmine_gtt_sync/issue_document.rb` `editable` comment)* |
| per-project editing schema | `read-contract` | trackers, all statuses, visible custom-field definitions, assignable users and versions, writable field names of a new issue on the first tracker | that `writable` covers every tracker and status; that the schema authorizes anything | *(documented, `lib/redmine_gtt_sync/project_schema.rb` `writable_and_references` comment)* |
| change feed | `read-contract` | summaries plus geometry after a cursor; `known_ids` on request | exactly-once delivery; deletion events; ordering across feeds of different users | *(documented, `lib/redmine_gtt_sync/change_feed.rb` module comment)* |
| time-entry list and create response | `time-entries` | the caller's own entries; issue subject only when the issue is visible | that totals cover entries the role may not see | *(documented, `lib/redmine_gtt_sync/time_entries.rb` `entry_hash` comment)* |
| member location list | `user-locations` | latest point and `last_heard` of every active member with a point, the caller included; `last_heard` is null for a point set in the profile | that a point is a verified position; that `last_heard: null` means the person never shared a location | *(documented, `lib/redmine_gtt_sync/user_locations.rb` `location_hash` comment)* |
| capabilities probe | `capabilities-probe` | plugin, Redmine, Rails and `redmine_gtt` versions, feature flags, text formatting, OAuth endpoints, public client ids, their redirect URIs and granted scopes | that it is confidential; that a feature flag authorizes anything | *(documented, `lib/redmine_gtt_sync/capabilities.rb` `report` comment)* |
| Connect page and the downloadable QGIS config | `oauth-setup` | instance URL, public client id, granted scopes, a QGIS configuration with no secret | that the client id is a credential | *(documented, `lib/redmine_gtt_sync/oauth.rb` `qgis_oauth2_config` comment)* |
| error bodies | all | fixed messages; 422 bodies carry Redmine's validation messages; the provisioning error flash carries the exception message to the administrator | that error bodies are free of model details | *(assumption, Q7)* |

Structural invariants that are guaranteed and promoted to §1.11: IRIs and
links always use the instance's configured origin
(`canonical-origin-not-request-host`); a confidential application's id never
appears (`only-public-clients-advertised`); a hidden issue or project never
appears, not even as an error that differs from a missing one
(`no-existence-leak`).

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
in-model *(assumption, Q15)*. There is no vendored third-party code.

## 1.10 Adversary model

The actor list assumes one Redmine instance run by one operator, with the
plugin installed and the REST web service on *(documented, README.md, Setup)*.

| Actor | In scope? | Capabilities held | Capabilities excluded | Goals | Provenance |
| --- | --- | --- | --- | --- | --- |
| Unauthenticated HTTP client | **yes** | any request to any route; reads the capabilities probe | holds no credential; cannot pass the gate unless an administrator granted the integration to Anonymous on a public project | reconnaissance; denial of service | *(documented, README.md, Endpoints)* |
| Authenticated user without integration access (no `use_gtt_sync`, or the module is off) | **yes** | valid API key or token; any request | none beyond Redmine's own grants | read issue data through the sync API that Redmine would refuse or that the operator did not open for integration | *(documented, README.md, How it works)* |
| Integration user (holds `use_gtt_sync` and `view_issues` in some projects) | **yes** | all contract endpoints for their projects; crafted ids, query ids, cursors, dates and bodies; large scopes | cannot act as another user; cannot change roles or settings | read other projects, private issues, private notes, others' time entries or locations; write for someone else; exhaust the server | *(documented, README.md, How it works)* |
| Holder of a narrow-scoped OAuth token (a client the user authorized, or a stolen token) | **yes** | the user's roles intersected with the token's scopes | cannot widen scopes; cannot use `admin` unless the application grants it | exceed the scopes, for example read issues with a token that lacks `view_issues`, or move the pin with a read-only token | *(documented, `app/controllers/gtt_sync_controller.rb` `publish_location` comment)* |
| State author (any Redmine user who writes issue content, with no sync credential) | **yes** | choose subjects, descriptions, notes, custom values, file names, category, version and project names | cannot call the sync API through this role alone | attack sync clients through the text and files they render | *(assumption, Q1)* |
| On-path network observer | **yes** | read and modify traffic when the instance is served over `http` | cannot break TLS when the operator serves `https` | steal tokens and keys; read issue data | *(assumption, Q14)* |
| Holder of `view_user_locations` | no | reads members' latest points by design | (trusted for positions by the operator's grant) | n/a | *(documented, README.md, Setup)* |
| Redmine administrator, operator and host | no | control settings, roles, OAuth applications, the database and the code; core lets an administrator act as another user through the API | (has already won) | n/a | *(assumption, Q1)* |
| An OAuth client the user authorized | no | holds the user's token by the user's choice | (trusted by the user) | n/a | *(assumption, Q1)* |

The co-tenant in this model is the user of another project on the same
instance: a report showing that a request authenticated for project A reads,
writes or learns the existence of project B's data without Redmine granting it
is `VALID` *(assumption, Q4)*. This project is not distributed, so there is no
Byzantine participant.

## 1.11 Security properties the project provides

Each property states its conditions, violation symptom, tier, what voids it,
and provenance. Resource properties state a threshold.

- **`runs-as-authenticated-user`** (`integration-gate`, `read-contract`, `time-entries`, `user-locations`): every contract endpoint resolves data as the authenticated user, through Redmine's own visibility scopes and safe attributes, and passes that user explicitly to every shaping module; the plugin never reads or writes with elevated rights. *Violation symptom*: `x-privilege-escalation` (a response or write exceeds what Redmine grants the user). *Tier*: security-critical. *Voided by*: nothing in configuration. Search: `grep -rn "User.current" lib` finds no use inside the shaping modules except as a default argument of `TimeEntries`. *(documented, README.md, How it works)*
- **`integration-gate-enforced`** (`integration-gate`): every project-scoped route requires `use_gtt_sync` on a project with the `gtt_sync` module enabled; reading locations requires `use_gtt_sync` and `view_user_locations` on the project; publishing a location and the Connect page require a signed-in user whose roles hold `use_gtt_sync` globally, which the built-in Non member role satisfies when it holds the permission and which does not check that any project has the module enabled (`app/controllers/gtt_sync_controller.rb:309`); the two provisioning routes require an administrator instead (`provisioning-admin-only`); the capabilities probe is public. *Violation symptom*: `x-auth-bypass`. *Tier*: security-critical. *Voided by*: nothing; granting the permission to Non member or Anonymous is a supported operator choice that opens the gate on purpose (§1.6). *(documented, README.md, Setup)*
- **`issue-data-needs-view-issues`** (`integration-gate`, `read-contract`, `time-entries`): every endpoint that returns issue data also requires `view_issues` on the project, answering 403 otherwise (`app/controllers/gtt_sync_controller.rb:456`); the cross-project branches intersect the project set with it. *Violation symptom*: `info-leak`. *Tier*: security-critical. *Voided by*: nothing. *(documented, `app/controllers/gtt_sync_controller.rb` `integration_allowed?` comment)*
- **`no-existence-leak`** (`read-contract`, `user-locations`): an issue or project the user may not see answers exactly like a missing one: 404 for a single id, omission from a batch, and 404 for a hidden project on every project-scoped route. *Violation symptom*: `info-leak` (existence oracle). *Tier*: security-critical. *Voided by*: nothing; response timing is not covered (§1.12). *(documented, README.md, Endpoints; `app/controllers/gtt_sync_controller.rb` `find_visible_project` comment)*
- **`subproject-gate-on-query-results`** (`read-contract`): issues that a saved query or a project with subprojects brings in are kept only when their own project passes `use_gtt_sync` (`app/controllers/gtt_sync_controller.rb:414`). *Violation symptom*: `x-auth-bypass` (an issue from a project without the module appears). *Tier*: security-critical. *Voided by*: nothing. *(documented, `app/controllers/gtt_sync_controller.rb` `project_bundle` comment)*
- **`private-notes-filtered`** (`read-contract`): a private note appears only for a reader with `view_private_notes` on the project or for its own author (`lib/redmine_gtt_sync/issue_document.rb:156`), matching Redmine core. *Violation symptom*: `info-leak`. *Tier*: security-critical. *Voided by*: nothing. *(documented, `lib/redmine_gtt_sync/issue_document.rb` `journals` comment)*
- **`per-section-visibility`** (`read-contract`, `time-entries`): every section of a document is filtered for the acting user by Redmine's own rule: journal details by `visible_details`, relations by the other issue's visibility (`lib/redmine_gtt_sync/issue_document.rb:281`), changesets by `view_changesets`, attachments by `Attachment#visible?` (`lib/redmine_gtt_sync/issue_document.rb:314`), custom fields by `visible_custom_field_values`, history labels only by record name and only for visible projects (`lib/redmine_gtt_sync/issue_document.rb:260`), and a time entry's issue subject only for a visible issue. *Violation symptom*: `info-leak`. *Tier*: security-critical. *Voided by*: nothing. *(documented, `lib/redmine_gtt_sync/issue_document.rb` module comment)*
- **`oauth-scope-ceiling`** (`integration-gate`, `user-locations`): over OAuth, every gate decision goes through `User#allowed_to?`, so the token's scopes cap the user's role permissions; on the cross-project branches a token without `use_gtt_sync` is served an empty result and a token with `use_gtt_sync` but without `view_issues` is refused with 403 (`app/controllers/gtt_sync_controller.rb:400`), and a token without `use_gtt_sync` cannot move the caller's pin. *Violation symptom*: `x-scope-bypass`. *Tier*: security-critical. Condition: OAuth authentication; API keys, HTTP Basic and session requests carry no scopes (§1.12). *Voided by*: a token that carries the `admin` scope for an administrator account, because Redmine core then treats the user as an administrator and skips the scope check (§1.6). *(documented, `app/controllers/gtt_sync_controller.rb` `publish_location` comment)*
- **`own-data-writes-and-reads`** (`time-entries`, `user-locations`): a created time entry always has the caller as author and user, and the issue and project of the path, whatever the body says (`app/controllers/gtt_sync_controller.rb:278`); the time-entry list returns only the caller's entries; a published location always lands on the caller's own row, with no id in the path. *Violation symptom*: `x-impersonation` (a write or read on another user's behalf). *Tier*: security-critical. *Voided by*: nothing. *(documented, README.md, Endpoints)*
- **`time-log-gated-by-core`** (`time-entries`): a create needs `Issue#time_loggable?` for the caller, which checks `log_time` and the closed-issue setting (`app/controllers/gtt_sync_controller.rb:260`), and assigns only Redmine's safe attributes. *Violation symptom*: `x-auth-bypass`. *Tier*: security-critical. *Voided by*: nothing. *(documented, `app/controllers/gtt_sync_controller.rb` `create_time_entry` comment)*
- **`location-no-history`** (`user-locations`): only the latest point and its timestamp are stored; each publish overwrites them, so no movement history is kept by the plugin. *Violation symptom*: `x-location-history-retained`. *Tier*: security-critical. *Voided by*: nothing in the plugin; database backups and Redmine's own logs are the operator's (§1.13). *(documented, `lib/redmine_gtt_sync/user_locations.rb` module comment)*
- **`location-input-validated`** (`user-locations`): only a GeoJSON Point, or a Feature wrapping one, with numeric coordinates in range is stored; anything else answers 422 and writes nothing (`lib/redmine_gtt_sync/user_locations.rb:68`). *Violation symptom*: `wrong-output` (malformed geometry stored). *Tier*: correctness-only. *Voided by*: nothing. *(documented, `lib/redmine_gtt_sync/user_locations.rb` `publish` comment)*
- **`request-caps`** (`read-contract`, `time-entries`): the issue batch accepts at most 100 raw tokens (`app/controllers/gtt_sync_controller.rb:70`), the change feed returns at most 200 entries per page (`lib/redmine_gtt_sync/change_feed.rb:24`), and the time-entry list at most 200 entries. Threshold: those three numbers per request; they count entries, not bytes, and the size of each issue document grows with its journals, attachments and custom values (§1.12 `response-size-bound`). *Violation symptom*: `unbounded-allocation`. *Tier*: security-critical. *Voided by*: nothing; the caps are constants (`app/controllers/gtt_sync_controller.rb:20`, `app/controllers/gtt_sync_controller.rb:24`, `lib/redmine_gtt_sync/change_feed.rb:24`) with no setting that changes them. The bundles and `known_ids` are not capped (§1.12). *(documented, `app/controllers/gtt_sync_controller.rb` `ISSUE_DOCUMENTS_LIMIT` comment)*
- **`strict-parameter-validation`** (`read-contract`, `time-entries`): malformed `ids`, `since`, `from`, `to` and `user_id` values answer 400 instead of being dropped or widened into a larger query; other parameters are never widened, but may answer 404 or an empty result instead (a non-numeric `project_id` or `query_id`, or `issue_id` on the time-entry list), and the integer parsing accepts Ruby's integer literal forms such as `0x10`. *Violation symptom*: `wrong-output`. *Tier*: correctness-only. *Voided by*: nothing. *(documented, `app/controllers/gtt_sync_controller.rb` `issue_documents` comment)*
- **`change-feed-at-least-once`** (`read-contract`): following `next_since` until `more` is false never skips a change: the cursor is an `(updated_on, id)` pair compared strictly, and rows younger than ten seconds are held back (`lib/redmine_gtt_sync/change_feed.rb:29`). Entries may repeat. *Violation symptom*: `wrong-output` (a change is lost). *Tier*: correctness-only. *Voided by*: a commit that takes longer than the settle delay, or a clock difference between application servers larger than it. *(documented, README.md, Endpoints)*
- **`canonical-origin-not-request-host`** (`read-contract`, `capabilities-probe`, `oauth-setup`): every IRI, attachment link, diff link and advertised OAuth endpoint is built from Redmine's protocol and host-name settings (`lib/redmine_gtt_sync.rb:12`), never from the request's `Host` header, so a forged header cannot redirect a client's sign-in. *Violation symptom*: `x-host-header-injection`. *Tier*: security-critical. *Voided by*: nothing in the plugin; a wrong host-name setting is the operator's (§1.13). *(documented, `lib/redmine_gtt_sync.rb` `canonical_base_url` comment)*
- **`only-public-clients-advertised`** (`capabilities-probe`, `oauth-setup`): the probe, the Connect page and the downloadable config name only non-confidential OAuth applications (`lib/redmine_gtt_sync/capabilities.rb:109`) and never a client secret; a stored uid that no longer resolves to a public application advertises nothing. *Violation symptom*: `info-leak`. *Tier*: security-critical. *Voided by*: nothing. *(documented, `lib/redmine_gtt_sync/capabilities.rb` `advertised_oauth_client_id` comment)*
- **`provisioning-admin-only`** (`oauth-setup`): creating or reconciling an OAuth application requires an administrator (`app/controllers/gtt_sync_settings_controller.rb:7`) and a CSRF-protected POST; it only ever writes public applications and never touches a confidential application of the same name. *Violation symptom*: `x-auth-bypass` or `x-csrf`. *Tier*: security-critical. *Voided by*: nothing. *(documented, `config/routes.rb` provisioning comment)*
- **`editing-contract-delegated`** (`read-contract`): the `editable`, `writable`, `status_transitions`, `can_*` and `can_edit_project` values come from Redmine's own methods for the acting user, and the role-permission matrix tests pin them to what Redmine enforces. *Violation symptom*: `wrong-output` (a client is offered an edit Redmine refuses, or hides one it allows). *Tier*: correctness-only, because Redmine enforces every write itself (§1.12). *Voided by*: nothing. *(documented, README.md, Endpoints)*
- **`asset-mirror-best-effort`** (`asset-mirror`): the mirror writes only under `public/plugin_assets` (the `redmine_gtt_sync` folder and a staging folder next to it, creating `public/plugin_assets` if missing), at paths derived from the plugin location and the Redmine root, and a failure is logged and never stops the boot (`lib/redmine_gtt_sync/assets.rb:37`). *Violation symptom*: `crash` (boot fails) or `wrong-output`. *Tier*: correctness-only. *Voided by*: nothing. *(documented, `lib/redmine_gtt_sync/assets.rb` `mirror` comment)*

### Worked routing examples

De-identified from the backtest, to show the §1.1 algorithm in use.

| Reported | Sink | Attacker needs | Symptom | Routes to | Licensed by |
| --- | --- | --- | --- | --- | --- |
| A user without `view_private_notes` reads another member's private note in the issue document | `GET /gtt_sync/issues/:id` journals | an integration account | info-leak | `VALID` | `private-notes-filtered` |
| A saved query run through a parent project's bundle returns issues from a subproject that never enabled the module | `GET /gtt_sync/projects/:id/bundle` with `query_id` | an integration account in the parent | x-auth-bypass | `VALID` | `subproject-gate-on-query-results` |
| An unauthenticated request to the probe reveals the Redmine and Rails versions | `GET /gtt_sync/capabilities` | network reach | info-leak | `KNOWN-NON-FINDING` **(closed)** | `public-capabilities-probe` via `capabilities-confidentiality` |
| A dispatcher sees the home location a colleague once entered in their profile | `GET /gtt_sync/projects/:id/user_locations` | `view_user_locations` | info-leak, privacy | `BY-DESIGN: property-disclaimed` **(escalated)** | `location-confidentiality-from-dispatchers` *(assumption, Q10)* |

Row 4 is the one to read twice. Its disclaimer is an **assumption** until the
maintainer answers Q10, so under `strict` the route escalates instead of
closing. If the maintainer instead rules that a profile home location must not
be listed, the row moves to §1.11 and the same report becomes `VALID`.

## 1.12 Security properties the project does *not* provide

Tier is the worst impact of a report the disclaimer would close. Where a
disclaimer rests on the absence of a statement rather than a stated limit, the
Conditions cell says so; such a disclaimer never closes a security-critical
report on its own (§1.17 silence floor).

| ID | The plugin does not provide | Conditions / boundary | Tier | False friend? | Provenance |
| --- | --- | --- | --- | --- | --- |
| `write-authorization` | Any authorization of issue, note, attachment, geometry or boundary writes. Redmine core decides; the plugin only advertises what it would decide. | `read-contract`; stated: the server still enforces everything on write | security-critical | **yes**: `editable: true` and `writable` look like a grant and are advice | *(documented, README.md, Endpoints)* |
| `write-conflict-detection` | Detection of conflicting writes. The plugin advertises `lock_version`; Redmine core rejects a stale write. | `read-contract`; stated | correctness-only | **yes**: the `lock_version` in a bundle is a snapshot, not a lock | *(documented, `lib/redmine_gtt_sync/capabilities.rb` `geometry_only_patch` comment)* |
| `output-sanitization` | Escaping, sanitizing or normalizing any text field: subjects, descriptions, notes, names, custom values, file names, changeset comments. | `read-contract`, `time-entries`, `user-locations`; absence-based | security-critical | no | *(assumption, Q7)* |
| `response-size-bound` | A cap or paging on the project and query bundles and on `known_ids`, and any bound on the size of one issue document, which grows with its journals, attachments and custom values. | `read-contract`; stated for bundles: a paged bundle is planned and gated on evidence; absence-based for document size | security-critical | no | *(documented, README.md, Endpoints)* |
| `rate-limiting` | Rate limits or quotas per user, token, route or address, including on the public probe and on location publishing. | all families; absence-based | security-critical | no | *(assumption, Q8)* |
| `deletion-events` | Deletion events in the change feed. Clients reconcile with `known_ids`. | `read-contract`; stated | correctness-only | no | *(documented, README.md, Endpoints)* |
| `snapshot-consistency` | A consistent snapshot across one bundle, or between the bundle and later feed pages. | `read-contract`; absence-based | correctness-only | no | *(assumption, Q12)* |
| `location-confidentiality-from-dispatchers` | Hiding a member's latest point from holders of `view_user_locations`. The list includes a point set as a home location in the profile, with `last_heard: null`. | `user-locations`; stated for published points, absence-based for profile points | security-critical | **yes**: `last_heard: null` does not mean the person never shared a location | *(assumption, Q10)* |
| `location-authenticity` | Any proof that a published point is where the person is. The server stores what the client sends. | `user-locations`; absence-based | security-critical | **yes**: `last_heard` looks like a device fix time and is the server's receive time | *(assumption, Q10)* |
| `api-key-scope-narrowing` | Scope narrowing for API keys, HTTP Basic and session requests. These carry the user's full role permissions on every endpoint. | `integration-gate`; stated: OAuth is recommended because tokens carry least-privilege scopes | security-critical | no | *(documented, README.md, Setup)* |
| `public-client-authentication` | Authentication of the client application. The managed applications are public PKCE clients with no secret; anyone can start a sign-in with the advertised client id. | `oauth-setup`, `capabilities-probe`; stated | security-critical | **yes**: the client id looks like a credential and is not one | *(documented, `lib/redmine_gtt_sync/oauth.rb` `advertisement` comment)* |
| `capabilities-confidentiality` | Confidentiality of the probe: versions, feature flags, text formatting, OAuth endpoints, public client ids, redirect URIs and scopes. | `capabilities-probe`; stated: a public feature-detection probe | correctness-only | no | *(documented, README.md, Endpoints; `lib/redmine_gtt_sync/capabilities.rb` `report` comment)* |
| `transport-security` | Confidentiality or integrity of requests and responses. TLS is the operator's. | all families; absence-based | security-critical | no | *(assumption, Q14)* |
| `timing-side-channels` | Equal response time for hidden and missing records. | `read-contract`; absence-based | correctness-only | no | *(inferred, Q4)* |
| `reconcile-preserves-custom-settings` | Keeping an administrator's custom redirect URIs or narrowed scopes on a managed application across a click on the set-up button. | `oauth-setup`; stated | correctness-only | no | *(documented, README.md, Setup)* |

Well-known attack classes for this category, each left to the integrator in
one sentence: **stored cross-site scripting and Markdown injection** through
issue text (clients escape every field); **path traversal** through attachment
file names (clients never use `filename` as a path); **bulk data scraping** by
an authorized integration user (rate-limit at the edge; the plugin answers
what Redmine grants); **token theft** over plain HTTP (serve `https`);
**phishing with the public client id** (Redmine's consent screen and the
user's judgement); **SQL injection** would be covered by the
`parameterized-queries` property that Q9 proposes.

## 1.13 Downstream responsibilities

What each integrator must do for §1.5 to §1.10 to hold. The Redmine operator:

- **Turn on the REST web service and serve Redmine over `https` only**, with
  the protocol and host-name settings matching the public URL, because the
  plugin builds every IRI and OAuth endpoint from them *(assumption, Q14)*.
  (`serve-https-with-correct-origin`)
- **Grant `use_gtt_sync` deliberately**, and grant `view_user_locations` only
  to dispatcher-like member roles, never to Non member or Anonymous
  *(documented, README.md, Setup)*. (`grant-permissions-deliberately`)
- **Prefer OAuth over API keys** for clients *(documented, README.md,
  Setup)*, and keep the `admin` scope off the managed applications
  *(assumption, Q6)*.
  (`prefer-oauth-least-privilege`)
- **Re-apply custom redirect URIs or scope changes** after clicking a set-up
  button again, because it resets the managed application to the plugin
  defaults *(documented, README.md, Setup)*. (`reapply-custom-oauth-settings`)
- **Rate-limit and restrict the instance at the edge**: the plugin has no
  limits of its own, the probe is public and the bundles are not paged
  *(assumption, Q8)*. (`rate-limit-at-the-edge`)
- **Restrict administrator accounts**: administrators provision OAuth
  applications, choose which ones the probe advertises and can act as other
  users through the API *(assumption, Q1)*. (`restrict-administrator-accounts`)
- **Treat database backups and access logs as location data** once location
  publishing is in use: the plugin keeps only the latest point, but backups,
  query logs and request logs can keep older ones *(assumption, Q10)*.
  (`protect-location-data-outside-the-plugin`)
- **Run the plugin's migration** before using the location endpoints
  *(documented, README.md, Installation)*. (`run-plugin-migrations`)
- **Keep Redmine, `redmine_gtt` and RGeo up to date**: geometry and
  permission rules come from them, and the plugin trusts their contracts
  (§1.9) *(assumption, Q15)*. (`keep-dependencies-current`)

The client author (QTask, the Georeport app, any other client):

- **Escape every text field** before rendering it as HTML or Markdown, and
  never use an attachment `filename` as a local path *(assumption, Q7)*.
  (`escape-every-text-field`)
- **Treat the editing contract as advice**: offer only what it allows, but
  expect Redmine to refuse a write, and handle a stale `lock_version`
  *(documented, README.md, Endpoints)*. (`treat-editing-contract-as-advice`)
- **Apply feed entries idempotently by issue id**, follow `more`, and
  reconcile deletions with `known_ids` *(documented, README.md, Endpoints)*.
  (`apply-feed-idempotently`)
- **Request only the scopes the probe advertises** and use PKCE
  *(documented, `lib/redmine_gtt_sync/oauth.rb` `scope_status` comment)*, and
  store tokens as securely as the platform allows *(assumption, Q20)*.
  (`request-advertised-scopes-with-pkce`)
- **Publish a location only with the user's consent** *(documented,
  README.md, Setup)*, and treat member locations as claims *(assumption,
  Q10)*.
  (`treat-locations-as-claims`)

## 1.14 Known misuse patterns

- **Granting `view_user_locations` to Non member or Anonymous on a public
  project.** Looks like convenient dispatch; it publishes members' positions to
  anyone. Instead: a member role for dispatchers *(assumption, Q2)*.
- **Rendering issue text from a bundle as HTML without escaping.** Looks safe
  because the data came from an authenticated API; any Redmine user who can
  write a subject or a note controls it. Instead: escape every field
  *(assumption, Q7)*.
- **Treating `editable: true` as permission to skip error handling.** Looks
  like a grant; a workflow change or a stale `lock_version` still makes
  Redmine refuse the write. Instead: handle every refusal *(documented,
  README.md, Endpoints)*.
- **Using API keys for third-party clients.** Looks simpler; the key carries
  every permission the user has. Instead: OAuth with the advertised scopes
  *(documented, README.md, Setup)*.
- **Adding the `admin` scope to a managed application.** Looks like it helps
  administrators use QTask; it removes the scope ceiling for them. Instead:
  keep the plugin's scope list *(assumption, Q6)*.
- **Serving Redmine over `http`, or with a host-name setting that differs from
  the public URL.** Looks like it works; tokens travel in clear, and clients
  get IRIs and sign-in URLs for the wrong origin. Instead: `https` and a
  correct host name *(assumption, Q14)*.

## 1.15 Known non-findings (recurring false positives)

An exact match satisfies every field and the discharging claim. Conditions
describe what the code does, never how well the report was written.

| ID | Components | Symptom / attack class | What gets reported | Conditions for an exact match | Discharged by | Provenance |
| --- | --- | --- | --- | --- | --- | --- |
| `public-capabilities-probe` | `capabilities-probe` | info-leak | "unauthenticated endpoint discloses Redmine, Rails and plugin versions" or "sign-in requirement skipped" against `GET /gtt_sync/capabilities` | the endpoint is the probe and the report shows no issue, project or user data in the response | `capabilities-confidentiality` | *(documented, README.md, Endpoints; `lib/redmine_gtt_sync/capabilities.rb` `report` comment)* |
| `public-oauth-client-id` | `capabilities-probe`, `oauth-setup` | credential-leak | "OAuth client id exposed" on the probe, the Connect page or the downloaded QGIS config | the id belongs to a public application and the report shows no client secret or token | `public-client-authentication` | *(documented, `lib/redmine_gtt_sync/oauth.rb` `advertisement` comment)* |
| `location-update-columns` | `user-locations` | missing-validation | "`update_columns` skips model validations" in `publish` | the coordinates passed the shape and range checks before the write, and only the caller's row is written | `location-input-validated` | *(documented, `lib/redmine_gtt_sync/user_locations.rb` `publish` comment)* |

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
triage uses *(assumption, Q18)*.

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
  **documented**.
- `VALID` and `MODEL-GAP` are fail-safe and are not closes.

Record each outcome as `closed`, `provisional` or `escalated`. An escalated
finding keeps its disposition and goes to the maintainer; it is not a
`MODEL-GAP` *(assumption, Q19)*.

## 1.18 Open questions for the maintainers

Answer in one batch if you can, for example "Q1 yes, Q2 no, Q7 yes but ...".
Each question carries a proposed answer; "yes" accepts it.

**Wave 1: scope, configuration, side effects, coexistence**

- **Q1**: We believe the roles are: Redmine administrators and the operator
  are trusted for the instance; an API client user is trusted for exactly what
  Redmine grants them, narrowed by token scopes; the state author (any user who
  writes issue content, with no sync credential) is untrusted; and a client the
  user authorized is trusted by that user's choice. The plugin is a read-side
  shaper with two own-data writes, and every issue write is Redmine core's.
  Is that right, and is any role missing?
  - Proposed answer: yes, as stated; no role missing.
  - Lands in: §1.2, §1.3, §1.10 and §1.13; licenses the state-author rows and
    `OUT-OF-MODEL: adversary-not-in-scope` for administrators and authorized
    clients.
- **Q2**: We believe the REST web service must be on for the contract to work
  at all, `use_gtt_sync` may be granted to any role including Non member and
  Anonymous, and `view_user_locations` granted to Non member or Anonymous is
  unsupported. Also: publishing a location and the Connect page check
  `use_gtt_sync` across all of the user's roles, so a Non member grant lets
  every signed-in user publish a location even where no project enables the
  module. Confirm each stance, and whether that last behaviour is intended.
  - Proposed answer: yes to all three; the global check is intended.
  - Lands in: §1.4, §1.6, §1.11 `integration-gate-enforced` and §1.14; licenses `OUT-OF-MODEL: non-default-build` for a
    location leak that needs the unsupported grant.
- **Q3**: We believe the side-effects inventory in §1.5 is complete for the
  shipped code: no child processes, no dynamic code loading, no outbound
  network requests, no environment reads, database writes only for time
  entries, the caller's location, OAuth applications and settings, filesystem
  writes only by the boot-time asset mirror, two log warnings, and one
  application-wide Zeitwerk inflection. We also believe `test/` and the CI
  configuration are development tooling outside the model. Are these
  deliberate guarantees, so that a new side effect is a model change?
  - Proposed answer: yes; treat them as guarantees and review any new one.
  - Lands in: §1.2, §1.3 and §1.5.
- **Q4**: We believe the tenant boundary is the Redmine project and role: a
  request authenticated for project A can never read, write or learn the
  existence of project B's data unless Redmine grants it, and a report showing
  that is `VALID`. Timing differences between hidden and missing records are
  disclaimed. Confirm.
  - Proposed answer: yes to both.
  - Lands in: §1.10, and `timing-side-channels` in §1.12.
- **Q5**: We believe reports go through GitHub private vulnerability reporting
  on this repository (enabled) or the organization's default security policy,
  and that a `SECURITY.md` linking this model should be added once this wave
  is answered. The organization's shared security workflows stay outside the
  model. Confirm.
  - Proposed answer: yes; add `SECURITY.md` in the ratification commit.
  - Lands in: §1.1 and a new `SECURITY.md`.
- **Q6**: We believe the OAuth scope ceiling is a security-critical property,
  that a token carrying the `admin` scope voids it for administrator accounts
  (Redmine core skips the scope check for an administrator), that adding
  `admin` to a managed application is unsupported, and that API keys carry no
  scopes by design. Also: Redmine accepts HTTP Basic credentials too, and a
  contract route requested with a non-JSON format suffix (such as `.html`) is
  authenticated by the browser session, with no scopes and with Redmine's
  CSRF check on the writes. Confirm that both are supported and need no
  plugin-side restriction.
  - Proposed answer: yes to all.
  - Lands in: §1.4, §1.6, §1.7, §1.11 `oauth-scope-ceiling`, §1.12
    `api-key-scope-narrowing`, §1.13 and §1.14.

**Wave 2: inputs and outputs**

- **Q7**: We believe every text field in every response is exactly as
  untrusted as the user who wrote it, the plugin escapes nothing, and clients
  must escape before rendering and never use `filename` as a path; error
  bodies may carry Redmine validation messages. Confirm `output-sanitization`
  as a stated disclaimer.
  - Proposed answer: yes.
  - Lands in: §1.4, §1.7, §1.8, §1.12, §1.13 and §1.14; lifts the silence floor on
    `output-sanitization`.
- **Q8**: We believe the plugin sets no rate limits and no cap on bundles or
  `known_ids`, and leaves limits to the edge in front of Redmine; the batch,
  feed and time-entry caps are the only bounds. Confirm `rate-limiting` as a
  stated disclaimer and the edge as the operator's duty.
  - Proposed answer: yes.
  - Lands in: §1.7, §1.12 and §1.13.
- **Q9**: We believe every database access goes through ActiveRecord with
  bound values, and the one SQL fragment, in the change feed
  (`lib/redmine_gtt_sync/change_feed.rb:88`), interpolates only
  `Issue.table_name` and binds the cursor values. Confirm a new
  security-critical property `parameterized-queries` (symptom
  `x-sql-injection`, voided by nothing), and a §1.15 entry
  `change-feed-sql-fragment` for scanner reports of that interpolation. Until
  then the model claims nothing about SQL injection.
  - Proposed answer: yes to both.
  - Lands in: §1.11 and §1.15.
- **Q10**: We believe holders of `view_user_locations` may see every active
  member's latest point, including a home location set in the profile
  (listed with `last_heard: null`), that published points are the client's
  unverified claim, and that backups and logs outside the plugin are the
  operator's. Confirm all three as disclaimers, or rule that profile points
  must not be listed (which would make the worked example in §1.11 `VALID`).
  - Proposed answer: yes to all three.
  - Lands in: §1.7, §1.11 (worked example), §1.12 and §1.13.
- **Q11**: We believe the capabilities probe is public on purpose, including
  the plugin, Redmine, Rails and `redmine_gtt` versions, and that a report
  about that disclosure is a known non-finding. Confirm, or say whether the
  versions should move behind authentication.
  - Proposed answer: yes, public on purpose; already licensed by the README.
  - Lands in: §1.12 `capabilities-confidentiality` and §1.15; a "no" would add
    a hardening issue instead.
- **Q12**: We believe per-request work is linear in the number of issues,
  journals, attachments and custom values in scope, that bundles are not a
  consistent snapshot, that feed entries may be delayed by clock differences
  between application servers, and that only super-linear work or a hang on
  crafted parameters is a bug. Confirm.
  - Proposed answer: yes.
  - Lands in: §1.5, §1.7 and §1.12 `snapshot-consistency`.

**Wave 3: network, integrity and the platform**

- **Q13**: We believe PKCE enforcement, token lifetime, refresh, revocation,
  redirect matching and the consent screen are Redmine core's Doorkeeper
  configuration, outside this model, and that a plugin that adds external
  sign-in to Redmine is a separate product. Confirm.
  - Proposed answer: yes.
  - Lands in: §1.3 and §1.9.
- **Q14**: We believe the operator must serve Redmine over `https` with the
  protocol and host-name settings matching the public URL, that `http` is
  unsupported in production, and that an on-path observer is in scope only
  when that duty is not met. Confirm.
  - Proposed answer: yes.
  - Lands in: §1.6, §1.7, §1.10, §1.12 `transport-security`, §1.13 and §1.14.
- **Q15**: We believe Redmine core, Doorkeeper, `redmine_gtt`, RGeo,
  PostgreSQL with PostGIS and Rails are trusted for the contracts in §1.9, and
  the plugin calling them wrongly is in-model. Confirm.
  - Proposed answer: yes.
  - Lands in: §1.9 and §1.13.
- **Q16**: We believe settings outside the repository (branch rules, CI
  triggers, the organization's security workflows) are operator
  configuration, not model content; at the modeled commit `main` has no
  branch protection and no ruleset. Confirm, and say whether a branch rule
  should be added as an issue.
  - Proposed answer: yes, outside the model; file the branch rule as an issue.
  - Lands in: the notes only.
- **Q17**: The comment on `integration_allowed_globally?` says
  `Project.allowed_to_condition` does not apply OAuth scopes; in Redmine
  6.1-stable it does. We believe the model should rely only on the plugin's
  own `User#allowed_to?` checks, which hold either way, and the comment should
  be corrected or scoped to the RedMica version it describes. Confirm.
  - Proposed answer: yes; file the comment fix as an issue.
  - Lands in: §1.11 `oauth-scope-ceiling` stays as written; the notes.

**Wave 4: meta**

- **Q18**: We believe the model is bound to commit `7ed1c5b` and re-run at the
  next release, at a §1.16 trigger, and when a new endpoint lands. Confirm.
  - Proposed answer: yes.
  - Lands in: §1.1 and §1.16.
- **Q19**: We believe the triage policy is `strict`, the model may be used for
  triage before it is accepted (escalation is then a normal outcome), and
  *accepted* requires zero inferred and zero assumption tags. Confirm.
  - Proposed answer: yes.
  - Lands in: §1.1 and §1.17.
- **Q20**: We believe this model covers the server side only, and the QTask
  client model covers token storage, offline packages and rendering on the
  user's machine; each names the other in §1.1. Confirm the split.
  - Proposed answer: yes.
  - Lands in: §1.1 and §1.3.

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
and the exporter's `description` and trust-boundary text were completed by
hand after export, as the exporter asks. Triage reads the prose and the YAML,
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
