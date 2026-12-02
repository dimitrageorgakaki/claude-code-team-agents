---
name: add-endpoint
description: Checklist for adding or changing a browser-reachable HTTP route end to end (API contract, permission, routing, handler/service/repository, frontend, tests). Use when a task adds or changes a path in an API spec.
---

# Add an endpoint end to end

This file says what to touch, in what order, and who does it. It does not restate the rules: they live in the root `CLAUDE.md` and the owning module's guide, so read them for what the rules are today. Open `.claude/team.md`, the root `CLAUDE.md` and the owning module's guide first.

Extend a similar existing endpoint rather than writing a parallel one. If the feature needs a new table, permission or concept, have the design checked before step 1 (`/design-check`, or `team-architect` in team mode).

In team mode: the agent that owns the API spec (per `.claude/team.md`) does steps 1, 2 and 4-5; whoever owns the routing config does step 3, and `team-devops` any infrastructure entry it needs; `team-frontend` step 6; `team-qa` step 7. The orchestrator hands each later agent the contract from steps 1-2.

## 1. Contract
- Add the path, schemas and operation id to the API spec, then regenerate whatever the project generates from it. Never hand-edit generated code.

## 2. Permission
- Reuse a permission only if it means exactly what this endpoint needs; otherwise add one where the guide says permissions live, and update every file that must mirror the list (`.claude/team.md`, "Files that must agree").

## 3. Routing
- A route is not reachable until every layer in front of the service knows it: API gateway, reverse proxy, ingress, allowlist. Add the entry with the same operation id, and a timeout only if the guide says how to choose one.

## 4. Layers
- Handler, service, repository (or the project's equivalent layering), wired as the module's guide describes. Data scoping follows the guide's rules.

## 5. Server-paged lists
- Only if the endpoint feeds a server-sorted or server-paged list: the columns the UI may sort by must be the ones the backend can sort by, with a unique tie-break for stable paging.

## 6. Frontend
- Add the call and its test as the frontend's guide describes, and mirror any new permission or type.

## 7. Verify
- The module's lint and tests, the routing config's tests, the frontend's lint and tests (commands in `.claude/team.md`).
- Check that the new route actually appears in the routing config: a test of the handler alone cannot see a route nobody routes to.
- Report what was actually run and what was not.
