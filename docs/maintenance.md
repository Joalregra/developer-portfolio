# Maintenance

How the portfolio is kept up to date once it is in production. Setting it up, deploying and rolling back are in [`deploy.md`](deploy.md); how the assistant works and fails is in [`chat-flow.md`](chat-flow.md).

Replace `yourdomain.com` with your own domain. Server commands assume the repository is cloned in `~/portfolio`.

## Calendar

| How often | Time | What |
|---|---|---|
| Automatic | none | Ubuntu security patches (`unattended-upgrades`), certificate renewal (Caddy), log retention (cron, 09:15 UTC), Lightsail snapshots, Dependabot pull requests |
| Weekly | 10 min | `health.sh`, `verify.sh`, Dependabot alerts and pull requests, failed workflows |
| Monthly | 60 to 90 min | OS patches and reboot, Caddy and Gedocs images, dependencies from `develop` to `main`, one real chat question, provider quota, costs, cleanup |
| Quarterly | 2 h | Rotate the secrets that are due, restore test, access and firewall review, DNS export, content and links review, end-of-support dates |
| Yearly | half a day | Architecture, costs and free plans, domain renewal, major version moves, rebuild drill, update this guide |
| On an event | as needed | Critical vulnerability, leaked key, retired model, monitor alert |

Pick a low-traffic maintenance window and keep it away from 08:00 UTC (Gedocs nightly reset) and 09:15 UTC (retention).

## Rules

1. Every code change goes through Git: `develop`, pull request, CI, `main`. On the server only the `.env` files are edited, because they are not in Git.
2. One change at a time, with a way back decided before starting.
3. Verify after every change with the two scripts, not by eye.
4. Write down every maintenance session and incident (see [Log](#log)).
5. Security patches have a deadline:

| Severity | Examples | Deadline |
|---|---|---|
| Critical, or actively exploited, in something exposed to the internet | Caddy, OpenSSH, Docker, FastAPI or Starlette, the kernel | 48 hours |
| High | A dependency with code execution on a path the app uses | 7 days |
| Medium | Transitive dependency, hard preconditions | Next monthly cycle |
| Low | Minor issues | Quarterly cycle |

Never do these:

- `docker volume prune` or `docker system prune --volumes`: they delete Caddy's certificates, the Gedocs database and the API's `api_state` volume (answer cache and the day's token budget).
- Turn on the Cloudflare proxy (orange cloud) for the API or Gedocs host names: it breaks the per-visitor limits.
- Run uvicorn with more than one worker: the limits live in memory and the state file has one writer.
- Open new ports in the Lightsail firewall.
- Upgrade the Ubuntu release in place without a snapshot.

## The two scripts

| Script | Where it runs | What it checks | Cost |
|---|---|---|---|
| [`deploy/scripts/health.sh`](../deploy/scripts/health.sh) | On the server | Disk, memory, containers, log rotation, state volume, pending patches, certificates, last retention run, API log events of the last 24 hours | Read only |
| [`deploy/scripts/verify.sh`](../deploy/scripts/verify.sh) | Any machine with curl | Site, security headers, `www` redirect, API health, closed docs, CORS, Gedocs | No model quota |

```bash
bash ~/portfolio/deploy/scripts/health.sh                  # on the server
bash deploy/scripts/verify.sh yourdomain.com               # from your machine
```

Both exit with 1 when something fails. A `[WARN]` is noted and solved in the monthly window, except for disk, memory and certificates. CI checks their syntax and runs `shellcheck` on them.

## Procedure for a server change

1. **Prepare:** read the release notes. Decide how to go back and what would make you stop.
2. **Baseline:** `health.sh` and `docker ps --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}'`.
3. **Way back:** for a medium or high risk change (Docker, kernel, Caddy, a major version) take a manual Lightsail snapshot and wait for it. Before editing a `.env`, copy it to a folder with mode `700`.
4. **Apply**, one component at a time.
5. **Verify:** `health.sh`, `verify.sh`, `docker compose logs --since 10m api` and one real question in the chat.
6. **Record** it in the log.
7. **Go back** as soon as the stop criterion is met: no healthy container after 5 minutes, unexplained `verify.sh` failures or the API answering 5xx. See [Rollback](deploy.md#rollback).

## Routines

### Weekly

- `health.sh` with no `[FAIL]`, and `verify.sh` passing.
- Uptime alerts of the week, if any, written down with their cause.
- Dependabot: alerts first, then pull requests (see [Dependencies](#dependencies)).
- No workflow failing in the *Actions* tab.

### Monthly

The day before: merge the green Dependabot pull requests into `develop` and open the pull request from `develop` to `main`, without merging it.

In the window:

1. Baseline and a manual snapshot (keep the two most recent).
2. OS and Docker patches, then reboot if `health.sh` asks for it. Everything must come back by itself.
3. Third-party images: Caddy and Gedocs.
4. Merge `develop` into `main`. Check that the `deploy` job is green and not *skipped*, and that the Cloudflare build finished.
5. `verify.sh`, `health.sh` and one real chat question.
6. Cleanup of images and logs, and the log entry.

Afterwards: AWS bill (only the Lightsail instance), Groq usage and that `GROQ_MODEL` and `GUARD_MODEL` are still offered, and the database size (`SELECT pg_size_pretty(pg_database_size(current_database()));`).

### Quarterly

- Rotate the secrets that are due (see [Secrets](#secrets)).
- Restore test (see [Backups](#backups-and-recovery)).
- Server access: `sudo sshd -T` shows password authentication off; `~/.ssh/authorized_keys` holds only your keys and the forced-command deploy key; only ports 22, 80 and 443 (and UDP 443) are open.
- Accounts: multi-factor authentication on AWS, Cloudflare, GitHub, Neon and Groq; no unexpected deploy keys, API tokens or collaborators.
- Export the DNS records.
- Content: projects, CV, live links, and the assistant's knowledge files, which must agree with `frontend/src/data/`.
- Lighthouse scores of `/es/` and `/en/`.
- [End-of-support dates](#end-of-support-dates): anything due in the next six months goes on the calendar.

## Components

### Operating system and Docker

`unattended-upgrades` installs Ubuntu security updates only. It does not update Docker (another repository) and it does not reboot.

```bash
sudo apt update && apt list --upgradable
sudo NEEDRESTART_MODE=a apt upgrade -y
ls /var/run/reboot-required 2>/dev/null && echo "reboot needed"
```

Cleanup, monthly:

```bash
docker system df
docker image prune -a -f --filter "until=720h"     # unused images older than 30 days
sudo journalctl --vacuum-time=30d
df -h /                                            # keep it under 70 %
```

Old API images can be pulled again from GHCR. Compose must be 2.24 or later. Container log rotation is set on the host in `/etc/docker/daemon.json` (`deploy.md`, server preparation) and applies to containers created after Docker was restarted with it.

### Shared Caddy

It is the only thing exposed to the internet, so its image (`caddy:2-alpine`) is updated monthly. `Caddyfile` changes already arrive with every deploy.

```bash
cd ~/portfolio/deploy/proxy
docker compose pull && docker compose up -d        # a few seconds of downtime
docker compose logs --tail 50 caddy
```

Certificates live in the `caddy_data` volume. If Caddy fails to start twice, check DNS and ports before retrying: Let's Encrypt limits how many certificates it issues per week. A new major tag is tried in a pull request, and the image that validates the `Caddyfile` in `.github/workflows/ci.yml` changes with it.

### API

Changes reach the server only through `main`. A green check is not enough: confirm the deploy as in step 9 of the setup in [`deploy.md`](deploy.md).

Rebuilding is what brings the base image's system patches. The image is rebuilt when something under `backend/` or `deploy/` is merged, or by a manual *Deploy API* run on `main`. A scheduled trigger would deploy with nobody watching, so there is none.

**Models are the fragile part.** A provider can retire a model without any change in this repository:

- `provider_request_failed` in `health.sh`: the main model is gone or the key is wrong. Change `GROQ_MODEL` in `deploy/api/.env`, run `docker compose up -d api` and ask a real question.
- `guard_unavailable`: the classifier fails and messages are no longer screened by it (the local checks still apply). Check `GUARD_MODEL`.
- `provider_failed`: quota or outage.

### Database

- Migrations run by hand from a developer machine, never from the server (`deploy.md`, daily operation).
- The chat log keeps the question with email addresses and phone numbers masked, and the retention job deletes rows after 90 days. If the database grows anyway, check `CHAT_LOG_RETENTION_DAYS` and the cron entry.
- Read the provider's maintenance notices.

### Frontend

```bash
cd frontend
nvm use                      # version in .nvmrc
npm ci && npm outdated
npm audit
npm run build
npx wrangler dev             # preview with the real headers
```

In the preview: no Content-Security-Policy messages in the console, `/es/` and `/en/` load, an unknown path shows the 404 page and a quick question answers.

Move `compatibility_date` in `wrangler.jsonc` only when upgrading wrangler: a date newer than the installed runtime stops `wrangler dev`.

### Gedocs demo

Maintained in its own repository. On the server: `git pull --ff-only`, `docker compose pull`, `docker compose up -d` in its folder. Then check that a role can sign in, that an uploaded file still opens with its sandbox policy, and the next morning that the nightly reset ran.

## Dependencies

- Dependabot opens weekly version updates against `develop`, grouped by ecosystem for minor and patch releases. Majors come one by one.
- Its **security** updates always target `main`. Merging one that touches `backend/` or `deploy/` deploys it, so review it first.
- Read the diff and wait for green CI. A pull request older than 30 days is no longer rebased by itself: comment `@dependabot rebase`. Do not resolve a lockfile conflict by hand.
- The `backend-image` job builds the API image and starts it, so a change of base image or dependency is tried there. What CI does not cover: the actions used only by *Deploy API*. Check them with a manual run from `develop`, which builds without publishing or deploying.
- The Python version is raised by hand, in `backend/.python-version` (read by the workflows and uv), the Dockerfile and `pyproject.toml` at once. The Node version lives in `frontend/.nvmrc`.
- Rebuild the local environment with `cd backend && uv venv --clear && uv pip install -r requirements-dev.txt`. The `requirements*.txt` files stay the source of truth.
- Avoid releases published in the last few days. `npm audit fix --before=<date>` applies a fix with that limit.
- CI fails on high or critical advisories in the frontend's production dependencies and on any known advisory in the backend's (`security` job). Development tools are reviewed monthly with `npm audit`.

Local checks equal to CI:

```bash
cd backend && ruff check . && ruff format --check . && mypy app tests evals && pytest && pip-audit -r requirements.txt
cd frontend && npm run format:check && npm run lint && npm test && npm run build && npm run test:layout && npm run lighthouse
```

## Secrets

| Secret | Lives in | Rotate | How | Check |
|---|---|---|---|---|
| `GROQ_API_KEY` | `deploy/api/.env` | 6 months | New key at the provider, edit, `docker compose up -d api`, then delete the old one | A real question |
| `GEMINI_API_KEY` (optional) | `deploy/api/.env` | 6 months | Same | `/health` |
| `CANARY_TOKEN` | `deploy/api/.env` | Only if leaked | Generate (command in `.env.example`), edit, restart. It changes the prompt, so the saved answer cache is dropped | A real question |
| `portfolio_app` password | Neon and `deploy/api/.env` | 12 months | `ALTER ROLE` with the owner, then edit `DATABASE_URL` right away | No `chat_log_failed` |
| `portfolio_retention` password | Neon and `.env.retention` | 12 months | Same, with `RETENTION_DATABASE_URL` | Run the retention job by hand |
| Database owner password | Password manager only | 12 months | Provider console | `alembic current` |
| `DEPLOY_SSH_KEY` | GitHub environment and `authorized_keys` | 12 months | Add the new public key with the same `command=` prefix, replace the secret, run *Deploy API*, then remove the old line | `deploy` job green |
| `DEPLOY_KNOWN_HOSTS` | GitHub environment | If the host key changes | `ssh-keyscan` again | `deploy` job green |

**If a secret leaks:** revoke it at the provider first, then issue and deploy a new one, then clean up. Removing the commit is not enough. Local development must not use production keys, and no real value belongs in a chat, a screenshot or a document.

## Backups and recovery

| What | Original | Backup |
|---|---|---|
| Code | GitHub | Local clones |
| Container images | GHCR | `sha-<commit>` tags |
| `.env` files | Only the server | A password manager. This is the weakest link: update the copy at every change |
| Server | Lightsail | Automatic and manual snapshots |
| Database | Neon | The provider's history window and the SQL in `backend/sql/` |
| State file (`api_state`) | Server | None needed: it is rebuilt, at the cost of the cache |
| Certificates | `caddy_data` | Part of the snapshot, and reissued if lost |

**Restore test (quarterly):** create a new instance from the last snapshot without the static IP, stop every container first (`docker stop $(docker ps -q)`) so it requests no certificate and writes nowhere, check that the repository, the `.env` files and the images are there, note how long it took, and delete the instance (it is billed while it exists).

To recover for real, create the instance from the snapshot and move the static IP to it; DNS does not change.

## Monitoring and costs

| Alert | How | Threshold |
|---|---|---|
| Site down | HTTP monitor on `https://yourdomain.com/es/` | Not 200 |
| API down | Keyword monitor on `https://api.yourdomain.com/health` | `"status":"ok"` missing |
| Gedocs down | HTTP monitor on its login page | Not 200 |
| Instance saturated | Lightsail alarms | CPU over 80 % for 15 minutes, failed status check |
| Unexpected cost | AWS Budgets and anomaly detection | Any alert |
| Failed deploy | GitHub Actions email notifications | Any failure |

### Setting up the uptime monitors

They live outside the repository. A free external service is enough, for example [UptimeRobot](https://uptimerobot.com):

1. Create the account with an address you read, and turn on multi-factor authentication.
2. New monitor of type **HTTP(s)**: `https://yourdomain.com/es/`, the shortest free interval, email alert.
3. New monitor of type **Keyword**: `https://api.yourdomain.com/health`, keyword `"status":"ok"`, alert when it does **not** exist. An error page served by the proxy does not contain it.
4. New monitor of type **HTTP(s)**: `https://gedocs.yourdomain.com/login`.
5. Test it: in the maintenance window run `docker compose stop api` in `deploy/api`, wait longer than the interval, check that the alert arrives, then `docker compose up -d api`.

A monitor only requests public pages, so it spends no model quota. Headers, CORS and the closed API docs are checked by `verify.sh`, not by the monitor.

A stopped instance is billed like a running one.

## Incidents

Look before touching: `health.sh`, `docker ps`, `docker compose logs --tail 100 api`. The symptoms of the deployment itself are in [Troubleshooting](deploy.md#troubleshooting).

| Symptom | First step |
|---|---|
| The site does not open | `verify.sh` tells the site, the API and Gedocs apart |
| The assistant misbehaves or spends too much | `CHAT_ENABLED=false` in `deploy/api/.env` and `docker compose up -d api` stops it without a deploy |
| Disk full | `docker system df`, then `docker image prune -a -f --filter "until=168h"` and `sudo journalctl --vacuum-size=200M` |
| A key leaked | [Secrets](#secrets): revoke first |
| Critical vulnerability announced | Deadline above. If it can be exploited from the internet, do not wait for the window |

After a real incident write five lines: what happened, how you noticed, the cause, the fix and what would prevent it.

## End-of-support dates

Check them again every quarter on [endoflife.date](https://endoflife.date).

| Software | Used by | Security fixes until | Plan |
|---|---|---|---|
| Node 24 | Frontend build and CI (`.nvmrc`) | April 2028 | Move to Node 26 during 2027: `.nvmrc`, `engines`, `@types/node` and `deploy.md` |
| Python 3.14 | API | October 2030 (bug fixes until October 2027) | Move when bug fixes end or a dependency asks for it |
| Ubuntu 24.04 LTS | Instance | 2029 | Prefer a new instance built with the runbook over an in-place upgrade |
| Docker, Caddy, PostgreSQL | Server and database | Varies | Review quarterly |

## Log

Keep a private table with one row per session or incident:

| Date | Type | What was done | Versions before and after | `health.sh` and `verify.sh` | Notes |
|---|---|---|---|---|---|
