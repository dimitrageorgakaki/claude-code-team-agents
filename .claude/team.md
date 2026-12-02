# Team configuration

The one project-specific file of the team setup. The agents, skills and hooks are
generic; everything they need to know about *this* project lives here, so a change
of layout is an edit to this file and nothing else. The example below is for a
typical full-stack repository: replace it with yours.

The agents also read the project's root `CLAUDE.md` and the guide of each module
they touch. This file does not restate those rules; it says who owns what and
where the rules are.

## Ownership

Each writer edits only its own directories. Two writers never run in the same
directory at once, because every agent shares one checkout.

| Agent | May edit | Guides to read first |
| --- | --- | --- |
| `team-backend` | `backend/`, `db/migrations/` | `backend/CLAUDE.md` |
| `team-frontend` | `frontend/` | `frontend/CLAUDE.md` |
| `team-devops` | `infra/`, `.github/workflows/` | `infra/README.md` |
| `team-qa` | test files and test fixtures in any module | the touched module's guide |

The architect, reviewer and security agents edit nothing.

To add a writer (a second service, a mobile app), copy `agents/team-backend.md`
to `agents/team-<name>.md`, change its `name` and `description`, and add a row here.

## Contract order

The order writers run in when a change crosses modules. The owner of a contract
goes before its consumers.

1. The owner of the API spec (`backend/openapi.yaml`) changes it and regenerates.
2. Routing and authorization for a new route (gateway, reverse proxy, permission list).
3. Infrastructure the change needs (`team-devops`).
4. The consumers (`team-frontend`, other services), given the contract from steps 1-2.

## Commands

| Module | Lint | Test | Notes |
| --- | --- | --- | --- |
| `backend/` | `make lint` | `make test` | needs the local database (`docker compose up -d db`) |
| `frontend/` | `npm run lint` | `npm test` | |
| E2E | | `npm run e2e` | build the frontend first; a stale bundle fails like a product bug |

## Rule sections

The sections of the root `CLAUDE.md` that the architect and reviewer check every
plan and diff against. Quote each heading exactly: `.claude/bin/team check`
fails when a quoted section no longer exists in any `CLAUDE.md`.

- "Working agreements"
- "Conventions"

## Files that must agree

Pairs of files that must change together, and the test that pins each pair.
A pair with no test is listed with "no test".

- `backend/openapi.yaml` and `frontend/src/api/types.ts`: `npm run check:api`

## Infrastructure limits

- Cloud access is read-only for agents: plan, never apply. `team-devops` reports
  what someone with access must run.
- Infrastructure changes cost a shared plan run on every push: batch them.

## Decision owners

Who decides what an agent must not decide on its own. The design-check skill and
the architect send open questions to these people.

- **Design lead:** approves any component, endpoint, table or column the agreed plan did not name.
- **Business-rule owner:** decides limits, time windows, uniqueness and "who may" rules.
