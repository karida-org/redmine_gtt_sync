# Threat model: notes from the first run

These notes go with `threat-model.md` at the repository root. They record how
the first draft was made, what did not fit the method, and the improvements
that were kept out of the model. The model describes the plugin as it is;
improvements go into issues.

## How the draft was made

- Method: the Alpha-Omega `threat-model` plugin, version 1.2.1 at commit
  `192fd60`, in draft-first mode, with the Geolonia question-bank extension
  (`threat-model-geolonia`).
- Modeled commit: `7ed1c5b` on `main` (version 0.5.0).
- Time spent: not measured precisely; one working session of the agent,
  most of it on reading the plugin's 27 shipped files and the Redmine core
  code the plugin delegates to.
- Sections of the Geolonia bank used: A (hosted service), C (multi-tenant
  service) and G (meta). The other sections (LLM in the loop, catalogues,
  command lines and Actions, infrastructure code) do not apply.
- Result of the first draft: 20 open questions in four waves of three to
  six, 177 documented claims, 5 inferred and 60 assumptions. After all
  answers: 179 documented and 70 maintainer claims, none inferred and no
  assumptions, so the model is accepted. The validator passes with one
  warning (length, see below).

## Where the questions came from

The model numbers its questions Q1 to Q20. Their sources:

| Model | Source |
| --- | --- |
| Q1 roles | Geolonia Q40, Q41 |
| Q2 configuration support | plugin wave 1 (configuration), Geolonia bank section A |
| Q3 side effects | plugin wave 1 (side-effects inventory) |
| Q4 tenant boundary | Geolonia Q60, Q61, Q42 |
| Q5 reporting channel | Geolonia Q112, plugin coexistence question |
| Q6 OAuth scope ceiling | Geolonia Q45 |
| Q7 to Q12 | plugin waves 2 and 3 (inputs, output, resources), adapted |
| Q13 OAuth server outside the model | Geolonia bank section A (identity provider) |
| Q14 transport | Geolonia bank section A (deployment) |
| Q15 dependencies | plugin §1.9 questions |
| Q16 settings outside the repository | Geolonia bank section G |
| Q17 code comment against host behaviour | new, see below |
| Q18 binding | Geolonia Q110 |
| Q19 triage policy | Geolonia Q111 |
| Q20 split with the client model | new, see below |

## Answers

The full questions and answers are in `threat-model-questions.md`. The
maintainer answered wave 1 in one batch in 2026-12. Q1, Q3 and Q4 were
accepted as proposed. The others:

- Q2: yes to the first three stances. The global check on location
  publishing and the Connect page is not intended. The model disclaims it in
  §1.12 (`per-project-gate-on-global-routes`) until it is fixed (candidate
  issue 12).
- Q5: yes, with a change. `SECURITY.md` names GitHub private vulnerability
  reporting as the main channel and e-mail as the alternative.
- Q6: yes to the scope ceiling, the `admin` scope escape, `admin` on a
  managed application being unsupported, API keys carrying no scopes, and
  HTTP Basic being supported. The session path through a non-JSON format
  suffix is not wanted. The model disclaims it in §1.12
  (`format-suffix-session-auth`) and does not call it supported (candidate
  issue 11).

The backtest was re-run on the changed areas. Three synthesized items now
close on maintainer claims, and two items were added for the new
disclaimers.

Waves 2 to 4 (Q7 to Q20) came back in a second batch: every proposed answer
was accepted as written. Q9 added the security-critical property
`parameterized-queries` and the known non-finding
`change-feed-sql-fragment`. Q16 and Q17 confirmed candidate issues 5 and 2.
After the re-run, all 17 synthesized backtest items close and all 10 real
items stay `VALID`; the SQL scanner case that was a `MODEL-GAP` now matches
the new non-finding.

## Questions the bank lacked

Written in the bank's style, as candidates for the next version of the bank.

- **Host application as the authorization engine.** "Does the project run
  inside a host application (a Rails engine, a plugin, an extension) that
  makes the access decisions for it? List which decisions are delegated, and
  say whether the model holds for every host version you support."
  Proposed answer: the delegated checks become dependency contracts in §1.9,
  and the host version range goes into §1.5. For this plugin, Redmine core
  decides visibility, write permissions and token scopes.
- **Token scopes and who bypasses them.** "If clients can hold narrowed
  tokens, are the scopes a ceiling on the user's permissions or a grant? Who
  bypasses them (administrators, a special scope), and is that supported?"
  Proposed answer: a ceiling, stated as a property, with the bypass as what
  voids it.
- **Code comments that disagree with the host.** "Do comments in the code
  describe host behaviour that a supported host version no longer has?"
  Proposed answer: the model relies only on checks that hold on every
  supported version, and the comment is fixed in an issue.
- **Personal data the service shows to other users.** "Does the service show
  one user's personal data (location, presence) to other users? Who may see
  it, for how long, and is it the user's own claim?" Proposed answer: a
  property for the access rule and disclaimers for authenticity and history.
- **Sibling client model.** "Is there a client whose security depends on this
  service? Which side models token storage, offline copies and rendering?"
  Proposed answer: each model names the other in §1.1 and states the split.

## What did not fit

- The plugin's role model has no place for a host application that is both a
  dependency and the component that makes most access decisions. The model
  treats Redmine core as an out-of-scope component with a dependency contract
  and writes the plugin's own properties as "runs as the user, through core".
- Four of the eight library dimensions (recursive topology, serialization,
  reference lifecycle, concurrency) are mostly not applicable. Three
  project dimensions were added: `x-authorization-delegation`,
  `x-oauth-scope-narrowing` and `x-existence-disclosure`.
- Two integrators: the Redmine operator who installs the plugin, and the
  authors of API clients. §1.13 is split by role.
- Length: the validator warns at about 12,700 words, against its 3 to 8 page
  range. The input table and the contract-dimension matrix account for most
  of it. This is within what the earlier Geolonia pilots saw for services
  and is left as it is.

## The companions

- `threat-model.yaml` is generated from the prose tables and bullets by a
  short script kept outside the repository. It reads the component, input,
  property, disclaimer, obligation and misuse lists and adds the obligation
  ids, build-flag lists and property kinds the sidecar schema requires.
  Regenerate it after every prose change, because it is bound to the prose
  hash. The script is not part of this repository, so the procedure does not
  depend on it: run the Alpha-Omega plugin's `threat-model-sidecar`
  specialist on the changed prose (it derives the YAML from the prose and
  writes the hash), then the plugin's `export_json.py`, then
  `validate_model.py threat-model.md threat-model.yaml --json-report
  threat-model.json --source-root .`. The validator fails when the hash, the
  confidence counts or any id no longer matches the prose.
- `threat-model.json` is produced by the plugin's exporter and then completed
  by hand: the `description` loses its provenance markup, and Q16, which lands
  only in these notes, gets a field text. The exporter also folds
  maintainer claims into documented and has no value for
  `OUT-OF-MODEL: dependency-contract`; §1.19 says so.
- The backtest routing table is producer-side scratch in `.threat-model/`,
  which is ignored by git. Only the totals are in §1.1.

## Host behaviour checked in Redmine core (6.1-stable)

- `User#allowed_to?` returns true for an administrator before the token
  scope check, and over OAuth `User#admin?` is true only when the token
  carries the `admin` scope. So only an administrator's token with the
  `admin` scope escapes the scope ceiling.
- Redmine also accepts HTTP Basic credentials, and a request with a non-JSON
  format suffix is not an API request, so the browser session authenticates
  it, without scopes (Q6; read from the code, not tried on an instance).
- `Project.allowed_to_condition` applies the token's scopes in 6.1-stable,
  which contradicts the comment on `integration_allowed_globally?` (Q17).
- For JSON and XML requests Redmine does not use the session to find the
  current user, so cross-site request forgery does not reach the API.
- API authentication needs the REST web service setting to be on.
- The OAuth server is core's Doorkeeper. PKCE and token lifetimes are its
  configuration, not the plugin's (Q13).

## Candidate issues kept out of the model

Done, with the change that settled them:

- 1: the README no longer links a repository that is not public.
- 2, 3 and 4: the code comments are corrected, and name the `admin` scope as the
  exception to token scopes.
- 6: the workflow comment about a private repository is gone.
- 10: `SECURITY.md` was added with wave 1.
- 11 (issue #104): the contract routes answer JSON only.
- 12 (issue #105): publishing a location and the Connect page need
  `use_gtt_sync` on a project that enables the module.
- 13: every address parameter must be one plain value; anything else is a 400.

Open, for the maintainer to decide:

- 5: `main` has no branch protection and no ruleset (Q16).
- 7: the user-locations list includes home locations from user profiles, with
  `last_heard: null`. Say so in the README, or make it opt-in (Q10).
- 8: no rate limiting and no cap on bundle size. The README now names both as
  the server's task; paging of bundles is tracked in issue #35 (Q8).
- 9: nothing keeps `view_user_locations` from being granted to the Anonymous
  role (Q2).

## Correction of 2026-12-24

A code review compared the accepted model with the code. The three points left
over from the review of the first model were settled like this:

- **Authorization**: the model now says what happens to a credential Redmine
  does not accept (401), to a token without a needed scope (403), and who may
  open the Connect page (administrators as well).
- **Input size**: the plugin does not limit the size of a request body, and the
  cross-project routes also grow with the number of projects. Both are stated.
- **Timing**: the ten-second delay, the clocks of the application servers,
  open transactions and daylight saving time are now one set of
  assumptions in §1.5, and `change-feed-at-least-once` names what voids it.
