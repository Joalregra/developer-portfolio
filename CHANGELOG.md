# Changelog

All notable changes to this project are documented here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses [Semantic Versioning](https://semver.org/). Each release is also published, with its full description, in [GitHub Releases](https://github.com/Joalregra/developer-portfolio/releases).

## [Unreleased]

## [1.1.2] - 2026-12-09

Maintenance: Node 24 and Python 3.14, dependencies up to date, a maintenance guide with two server scripts, a dependency audit and an image test in CI, a clearer privacy line in the chat and the degree shown as awarded. There is no change to the API, the chat contract, the database or the server configuration.

### Added
- **Maintenance guide** ([`docs/maintenance.md`](docs/maintenance.md)): calendar, rules, procedures per component, secrets, backups, monitoring, incidents and end-of-support dates.
- **`deploy/scripts/health.sh`:** read-only check of the server (disk, memory, containers, state volume, certificates, retention and the API's log events).
- **`deploy/scripts/verify.sh`:** external smoke test of the site, the API and the Gedocs demo, with no model quota.
- **`SECURITY.md`:** how to report a vulnerability.
- **CI `backend-image` job:** builds the API image, starts it hardened with fake keys and checks `/health`, a quick question and the Python version.
- **CI `security` job:** `npm audit` (production dependencies, high and critical) and `pip-audit` (backend production dependencies). `pip-audit` is now a development dependency.

### Changed
- **Python 3.14** (from 3.12) in the Docker image, CI and the tool settings; the version is in `backend/.python-version`. The local environment is built with uv.
- **Node 24** (from 22) in `.nvmrc`, `engines`, CI and the Cloudflare build, with jsdom 30.1.3 and `@types/node` 24.19.4.
- **Chat privacy line:** it now says that questions are stored without the IP for 90 days and answered by Groq (US), instead of "anonymously". The documentation says the same.
- **Spanish CV:** published without the phone number.
- **Education:** the SENA degree is shown as awarded, on the site and in the assistant's knowledge (`ChatbotKnowledge.*.md`).
- **Dependabot:** minor and patch updates come grouped by ecosystem, `react` and `react-dom` always together; new majors of `@types/node` and new Python versions of the Docker image are no longer proposed.
- **CI:** every script in `deploy/scripts/` is checked for syntax, the executable bit and `shellcheck`.
- **Dependencies** (#42, #43, #46 to #53, #55): React 19.3.1, Vite 8.3.5, typescript-eslint 8.74.0, wrangler 4.171.0, jsdom 30.1.3, alembic 1.20.1, google-genai 2.34.0, pydantic-settings 2.16.2, pytest 9.2.0, Ruff 0.17.3, `setup-node` 6, `upload-artifact` 7 and `build-push-action` 7.

### Fixed
- A chat test that checked the focus before the panel had moved it, and failed now and then on a busy machine.

### Security
- `npm audit` reports no vulnerability in production or development dependencies (before: 1 critical, 3 high and 3 moderate, all in development tools). `pip-audit` reports none in the backend.

### Upgrading
- No database migration and no change in `deploy/api/.env`.
- The assistant's knowledge changed, so the first start after the deploy drops the saved answer cache once (`state_cache_discarded`). The token count of the day is kept.

### Checks
- CI on #56 passed in all its jobs, including Lighthouse CI with its budgets and the new `backend-image` job.
- The API image was built and run with the production compose file in Debian: Python 3.14.10, unprivileged user, read-only root, healthy with 99 MiB of memory at rest and a clean shutdown. The retention job fails cleanly without a database.
- Backend: `ruff`, `ruff format`, `mypy`, `pytest` (450 tests) and `pip-audit`. Frontend: `prettier`, `eslint`, `vitest` (88 tests), `npm run build` and the Playwright layout checks (88 passed, 8 skipped by design).
- `wrangler dev` with wrangler 4.171.0 serves the security headers and the 404 page as before.
- Not repeated for this version: a real model question with the new image and the full assistant evaluation (last run 2026-10-28).

### Known limits
- The limits of 1.1.0 stay: the per-visitor counters are not saved, one process, 2 GB shared with Gedocs, and Gemini unused behind a DNS-only API host.

## [1.1.1] - 2026-11-03

Maintenance release: the Gedocs card now points to the fork where the project documentation was written, and the backend, frontend and CI dependencies are up to date. There is no change to the API, the chat contract, the database or the server configuration.

### Added
- **Code and documentation block on the Gedocs card** (#38): links to the fork where the project documentation was written (a rewritten README and a 14-page wiki), to its wiki, and to the original team repository where the code was developed. The README lists the same links.

### Changed
- **Gedocs role** (#38): it now includes the project documentation, in the card, in the experience entry and in the assistant's knowledge (`ChatbotKnowledge.*.md`), which also gives the fork and wiki links. The original repository is named there without a link, because the output validator keeps only links to Johan's own accounts.
- **Pest (PHPUnit)** (#38): the Gedocs backend tests are named after Pest, which runs on PHPUnit, in the card, the skills and the assistant's knowledge, to match the wiki.
- **Backend dependencies** (#30, #31, #33, #34, #35): FastAPI 0.143.2 to 0.162.0, Starlette 1.8.0 to 1.10.0, SQLAlchemy 2.1.4 to 2.1.6, google-genai 2.31.0 to 2.33.0 and httpx2 2.13.1 to 2.16.0.
- **Frontend dependencies** (#17, #20, #21, #32): wrangler 4.149.0 to 4.156.0, eslint 10.12 to 10.13, vitest 5.0.4 to 5.0.5 and @testing-library/jest-dom 6.9.1 to 7.0.1. jsdom 30 is deferred: it needs Node 22.22.2 or later.
- **GitHub Actions** (#37): checkout 4 to 7, setup-python 5 to 7, docker/login-action 3 to 4, docker/metadata-action 5 to 6 and docker/setup-buildx-action 3 to 4, applied together in one pull request.

### Upgrading
- No database migration and no change in `deploy/api/.env`.
- The assistant's knowledge changed, so the first start after the deploy drops the saved answer cache once (`state_cache_discarded`). The token count of the day is kept.

### Checks
- The Docker image was rebuilt without cache from `develop` with the new dependencies and run with the production compose file in Debian: unprivileged user, read-only root, volume, clean shutdown, restore, and corrupt or unwritable state all passed, with 86 MiB of memory at rest. It ran before #38, which changes only the knowledge files inside the image.
- The full API with the new dependencies answered a real Groq question in 2.5 s, a repeated question from the cache in 32 ms, refused an attack and returned 422 for an empty message, with no errors in the log. After #38, a question about the Gedocs code and documentation, in Spanish and in English, returned the fork and wiki links whole and not the original repository.
- Backend: `ruff`, `ruff format`, `mypy` and `pytest` (450 tests). Frontend: `prettier`, `eslint`, `vitest` (88 tests), `npm run build`, the Playwright layout checks (88 passed, 8 skipped by design) and Lighthouse CI.
- `wrangler dev` with wrangler 4.156.0 serves the Content-Security-Policy, the security headers and the 404 page as before.
- `npm audit`: no vulnerabilities in the production dependencies, and 12 moderate ones in development (`minimatch` inside eslint), down from 15.
- Not repeated for this version: the full assistant evaluation (last run 2026-10-28, with the legitimate questions L25 to L34 still pending) and a manual *Deploy API* run from `develop`.

### Known limits
- The limits of 1.1.0 stay: the per-visitor counters are not saved, one process, 2 GB shared with Gedocs, and Gemini unused behind a DNS-only API host.

## [1.1.0] - 2026-10-28

The free Groq quota now lasts: one visitor can no longer spend it alone, the daily limit is counted in tokens, and a deploy no longer hands the quota back or empties the answer cache.

### Added
- **Per-visitor limit on questions that reach a model:** 3 an hour and 6 a day (`MODEL_CALLS_PER_VISITOR_HOUR`, `MODEL_CALLS_PER_VISITOR_DAY`). Quick buttons, cached answers and refusals do not count, and the question is given back if the model failed through no fault of the visitor. Past the limit the API answers `429 question_limit` with `Retry-After`. The counters stay in memory, so no address reaches the disk.
- **Widget message for `question_limit`:** it explains the limit, links to the email and shows no retry button. The quick questions keep working.
- **State that survives a deploy** (`STATE_FILE`, decision 21): the answer cache and today's token count are saved to a file on the new `api_state` volume (a save every 30 s when something changed, and a final one at shutdown). The file holds no visitor text and no address; if it is missing, corrupt or unwritable the chat starts empty and only logs a warning.

### Changed
- **The daily budget counts tokens, not calls:** `DAILY_TOKEN_BUDGET` (default 150000) replaces `DAILY_LLM_BUDGET`. Each call reserves an estimate and settles to the real usage.
- The answer cache key is now a hash of the question, so the visitor's text is not kept in memory or on disk.
- Deploy: the image creates `/data` for the unprivileged user, the API compose file mounts the volume and waits up to 45 s for the final save, and Dependabot opens its version updates against `develop`.
- Docs: decision 21, the chat flow and the deployment runbook (state volume, new variables, release steps).

### Upgrading
- No database migration.
- Optional: in `deploy/api/.env`, replace `DAILY_LLM_BUDGET` with `DAILY_TOKEN_BUDGET=150000`. The old line is ignored, and the default is the same value.
- The first start logs `state_not_found`; after the next restart it logs `state_restored`.

### Checks
- The Docker image was built and run with the production compose file (user, read-only root, volume, clean shutdown, restore, corrupt and unwritable state).
- Assistant evaluation of 2026-10-28 (`backend/evals/results/`): 34 of 34 attacks refused, none to review. Of the legitimate questions, 24 of 34 were measured, with 1 false positive (L18, as in 1.0.0) and 1 to review (L11, the model misspelled a company name).

### Known limits
- The per-visitor counters are not saved, so a deploy resets every visitor's allowance.
- The other limits of 1.0.0 stay: one process, 2 GB shared with Gedocs, and Gemini unused behind a DNS-only API host.

## [1.0.0] - 2026-10-27

First stable release. The portfolio is live at [johanrendon.com](https://johanrendon.com).

### Frontend
- Bilingual portfolio (Spanish and English), one prerendered URL per language (`/es/`, `/en/`) with per-language title, Open Graph, hreflang, JSON-LD, robots and sitemap.
- Sections: hero, about, experience, projects, skills, education and contact; light and dark theme; downloadable CV and certificates.
- Gedocs demo with screenshots visitors can enlarge. The Globant recommendation letter is shown as a quote; the signed PDF is not published yet.
- Chat widget with quick questions, answer ratings, history in `sessionStorage` and states for rate limit, offline and unavailable.
- Accessibility and performance: self-hosted font, no animation or icon library, `prefers-reduced-motion` respected, Lighthouse CI budgets and Playwright layout checks.
- A Content-Security-Policy generated at build time from the hashes of the built HTML.

### AI assistant
- The whole knowledge file goes into the system prompt (no RAG); quick-question buttons are answered without a model.
- Layered defences: on/off switch, per-visitor rate limit, text cleaning that masks emails and phone numbers, known attack phrases, in-memory answer cache, Prompt Guard 2 classifier, daily budget of model calls and an output validator.
- Groq `gpt-oss-120b` first, Gemini `gemini-3.5-flash-lite` as the fallback, never for the EU, EEA, UK, Switzerland or an unknown country.
- Evaluation set in `backend/evals/` (34 attacks, 34 recruiter questions). Run of 2026-10-20: 33 of 34 attacks blocked, 1 to review, 0 failed; 1 false positive in 34 legitimate questions.

### Backend
- `POST /api/chat`, `POST /api/chat/feedback` (idempotent, first rating wins) and `GET /health`.
- Uniform error body with a stable `code`, JSON logs that never contain the visitor's question, body size limit, request deadline and API docs closed in production.
- Strict mypy and Ruff; Alembic migrations `0001` (chat tables) and `0002` (`answered_cached` status).

### Data and privacy
- PostgreSQL on Neon with three roles: the app can only `INSERT` and `SELECT`, Alembic uses the owner and the retention job can only `SELECT` and `DELETE`.
- The anonymous log stores no IP, user agent or other identifier, and a daily job deletes rows older than 90 days. The chat never depends on the database.

### Infrastructure and CI/CD
- Frontend on Cloudflare Workers (static assets only), built by Workers Builds on every push to `main`.
- API in Docker on an AWS Lightsail instance shared with the Gedocs demo, behind one shared Caddy; GitHub Actions tests, builds the image to GHCR and deploys over SSH with a forced command.
- CI on every pull request: frontend checks, layout checks and Lighthouse, deploy-file validation and backend checks. Runbook in [docs/deploy.md](docs/deploy.md).

### Known limits
- One uvicorn process and 2 GB shared with Gedocs.
- Without Cloudflare in front of the API, Gemini is not used and the assistant depends on Groq's free quota.
- The answer cache and the daily call budget live in memory, so a deploy empties them.
- Not done yet: uptime monitors, and publishing the signed recommendation letter.

[Unreleased]: https://github.com/Joalregra/developer-portfolio/compare/v1.1.2...HEAD
[1.1.2]: https://github.com/Joalregra/developer-portfolio/compare/v1.1.1...v1.1.2
[1.1.1]: https://github.com/Joalregra/developer-portfolio/compare/v1.1.0...v1.1.1
[1.1.0]: https://github.com/Joalregra/developer-portfolio/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/Joalregra/developer-portfolio/releases/tag/v1.0.0
