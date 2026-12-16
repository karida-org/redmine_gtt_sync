# Security policy

## Reporting a vulnerability

Please do not report a suspected vulnerability in a public issue or pull
request.

The main channel is GitHub's private vulnerability reporting on this
repository: open the Security tab and choose "Report a vulnerability".

If you cannot use GitHub, send the report by e-mail to
<support@karida.info> and start the subject with "Security". Reports sent
there are not shared publicly, and the maintainer reads them.

Include the endpoint involved, the plugin version or commit you tested, the
Redmine version, the roles and permissions of the account you used, and the
steps to reproduce. If the report needs two accounts, say which account did
what.

Problems in Redmine itself, in `redmine_gtt` or in a client application are
judged by those projects; see "Outside the project" below.

## What the project considers in scope

The threat model at the repository root, [`threat-model.md`](threat-model.md),
is this plugin's security contract. It lists the components in scope, the
inputs the plugin treats as untrusted, the protections it claims, and the
protections it deliberately does not provide. It is tied to a specific
commit, and a report is judged against the model for the version it was
found in. A report against a version older than the first model is judged
against the earliest model, taking into account how the code at that version
differs.

Two machine-readable companions sit beside it: `threat-model.yaml` and
`threat-model.json`. If they ever disagree with the prose, the prose wins.

## How a report is handled

Every report ends up with exactly one of the outcomes below. Section 1.17 of
the model gives the order in which they are checked.

- **A real vulnerability.** The report breaks a protection the model claims
  in section 1.11, for example reading an issue, a private note or a project
  that Redmine would not show you, getting past the integration gate or a
  token's scopes, or writing a time entry or location for another user.
- **A hardening suggestion.** No claimed protection is broken, but the code
  makes a mistake from section 1.14 easy to make. The maintainer decides
  whether to change it.
- **Intended behaviour.** The report is about something the model says the
  plugin does not protect against (section 1.12), such as scope narrowing
  for API keys, or authentication of the public OAuth client application.
  The reply cites the model, and section 1.13 says who is responsible
  instead. Where section 1.12 marks a gap as a planned fix, a report that
  confirms it is still welcome.
- **Outside the project.** The report concerns code the model places out of
  scope (section 1.3): Redmine core, including its write path, sign-in and
  OAuth server; `redmine_gtt`; and the client applications. It is forwarded
  to the right project where possible.
- **A dependency's own bug.** The plugin uses a library correctly and the
  library fails its own promise (section 1.9). It is forwarded upstream.
- **Outside the assumptions.** The report needs a configuration the model
  marks unsupported (section 1.6), control over something the plugin trusts
  (section 1.7), or an attacker who already has an administrator's or
  operator's access (section 1.10). The reply cites the section.
- **A known false alarm.** The report matches one of the recurring findings
  listed in section 1.15, such as the public capabilities probe or the OAuth
  client id shown to users.
- **Not covered yet.** The report fits none of the above. The model is
  revised first (section 1.16), and then the report is answered.

The model's header records whether it has been confirmed by the maintainer.
