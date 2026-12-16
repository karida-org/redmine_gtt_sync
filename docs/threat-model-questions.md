# Threat model: questions and answers

The first draft of `threat-model.md` asked the maintainer 20 questions in
four waves. Each question carried a proposed answer. This file keeps the
questions, the answers and the rulings, so that the model's
*(maintainer, 2026-12)* tags can be traced back to them.

## Answers

- **Wave 1 (Q1 to Q6)**, answered in 2026-12:
  - Q1, Q3 and Q4: accepted as proposed.
  - Q2: yes to the first three stances. The global `use_gtt_sync` check on
    location publishing and the Connect page is not intended. The model
    disclaims it in §1.12 (`per-project-gate-on-global-routes`) for the
    bound commit, and the fix is a candidate issue.
  - Q5: yes, with a change. `SECURITY.md` names GitHub private vulnerability
    reporting as the main channel and e-mail as the alternative.
  - Q6: yes to the scope ceiling, the `admin` scope escape, `admin` on a
    managed application being unsupported, API keys carrying no scopes, and
    HTTP Basic being supported. The session path through a non-JSON format
    suffix is not wanted. The model disclaims it in §1.12
    (`format-suffix-session-auth`) for the bound commit, and restricting it
    is a candidate issue.
- **Waves 2 to 4 (Q7 to Q20)**, answered in 2026-12: every proposed answer
  accepted as written. Q9 added the property `parameterized-queries` and the
  known non-finding `change-feed-sql-fragment`. Q16 and Q17 became candidate
  issues (see `threat-model-pilot-notes.md`).

## The questions as asked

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
