# Security policy

## Reporting a vulnerability

Please report security problems privately through GitHub's
**Security > Report a vulnerability** (private vulnerability reporting) on this
repository, not in a public issue. I aim to reply within 5 working days.

Useful details: the affected file or function, how to reproduce it, and the
impact you expect.

## Scope

This is a portfolio project. It is not used in production by me or anyone I
know of. Reports are still welcome, especially about:

- a temporary password or secret reaching a log, the audit trail, an output
  stream or a report;
- the redaction in `python/supportdiag` missing a common kind of secret or
  personal data;
- HTML injection in the generated reports;
- a change made by a `SupportOps` function when `-WhatIf` was used.

## How the code handles sensitive data

- Temporary passwords are generated with a cryptographic RNG and kept as
  `SecureString`; they are only converted to plain text at the moment the
  Microsoft Graph call needs them. They are stored with SecretManagement
  (`Set-Secret`) or returned to the caller, never written to disk by the module.
- The audit writer refuses any detail key that looks like a password, secret,
  token or credential, and refuses `SecureString` values.
- Password resets require the engineer to record how the caller's identity was
  verified.
- Generated HTML encodes every value.
- The diagnostics and log collectors redact before writing anything; the
  original text is never saved in the bundle.
- The CI workflow has a read-only token, does not persist checkout
  credentials, and pins every action to a commit SHA.

## Never commit

Tenant IDs with real data, certificates (`.pfx`), `.env` files, audit logs or
real diagnostics bundles. `.gitignore` excludes the common ones.
