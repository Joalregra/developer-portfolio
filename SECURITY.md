# Security policy

## Supported version

Only the latest release, which is the one running in production.

## Reporting a vulnerability

Please do not open a public issue. Use **Security > Report a vulnerability** on this repository (GitHub private vulnerability reporting). If that option is not available, write to the contact address published on the portfolio site.

Include the affected URL or file, the steps to reproduce it and the impact you expect. You can expect an acknowledgement within 7 days. This is a personal project: there is no bug bounty.

## Scope and rules

In scope: the code in this repository, the portfolio site and its chat API.

When testing, please:

- Do not run denial-of-service or load tests, and do not try to exhaust the assistant's model quota: it is a small free tier shared by every visitor.
- Do not access, change or keep data that is not yours.
- Test the code locally where you can (see the README).

The Gedocs demo linked from the portfolio is a separate project.

## How dependencies are kept up to date

See [docs/maintenance.md](docs/maintenance.md).
