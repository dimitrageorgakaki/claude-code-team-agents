---
name: design-check
description: Use when a plan for a change (endpoint, table, column, migration, permission, job, or a new call between services) is written but not yet coded, or when asked to check, sanity-check or review a design before implementing it. Read-only; runs before any code.
---

# Design check

Checks a plan against the request it came from, before code exists. A short "drop that" before coding is much cheaper than a review that removes half a PR. The default preferences it enforces: build the agreed plan and nothing more, extend what exists, send business rules to the person who owns them, keep PRs small and stacked, and bring numbers for any performance claim.

Edit no files and write no code. The output is a verdict and a message to send.

## 1. Inputs

- **The plan:** from the arguments, a file the user names, or the conversation.
- **The ask:** the request exactly as the lead, ticket or chat thread worded it. Every plan item is measured against it.

If either input is missing, ask for it in one line and stop.

## 2. Ground truth

Read these before you judge anything:
- `.claude/team.md` (who decides what), the root `CLAUDE.md` and the module guides that cover the area.
- What already exists on the main branch (`git fetch` first). Look for an endpoint, column, table, permission or job that could be extended.
- Notes on earlier decisions in this area (memory, ADRs, PR descriptions). A rejected idea stays rejected unless the lead reopens it.

## 3. The seven questions

Answer each one with evidence: a `file:line`, a commit, or a note.

1. **Ask vs plan.** Tag every plan item `asked`, `needed` (the ask can't ship without it) or `extra`.
2. **Reuse.** For every new endpoint, table, column, permission or job, name the existing thing it could extend instead. A new one is justified only if extending fails, and you must say how it fails.
3. **Business rules.** List every limit, time window, count, uniqueness rule and "who may" rule. For each one: who decided it? If nobody did, it becomes a question for the business-rule owner, not code.
4. **Guarantees and performance claims.** For every constraint, conflict response, lock, compare-and-swap, retry or extra index: what failure has actually been seen that it prevents? Database checks for mistakes only the backend could make (composite keys, generated columns, triggers) count here too. If none, cut it and list it as optional. For every choice justified by performance: what measurement backs it? If none, say what to measure (a query plan on production-shaped data, timings, row counts).
5. **Calls between services.** Draw every new service-to-service call. Does the reverse call already exist? Then it is a cycle. Does a service read another service's database directly instead of through its API?
6. **Infrastructure cost.** Does it need an infrastructure-as-code change, a permission grant, a scheduler, a runtime setting or a new secret? Name each one.
7. **Size.** What is the smallest first PR that ships the ask? What, if anything, goes in a stacked follow-up?

## 4. Output, in this order

```
**Verdict:** go / go after cuts / talk to <design lead|business-rule owner> first. One line on why.

**Minimal plan**
- <only `asked` and `needed` items, each reusing what Q2 found>

**Not included** (paste into the PR description)
- <cut item>: <one-line reason; "add it if X wants it">

**Questions**
- Business-rule owner: <each business rule from Q3 that nobody decided, one line each>
- Design lead: <each design change from the agreed plan, one line each>

**Chat draft** (5 lines max, plain words, no headings)
<message to the design lead: minimal plan + the questions>

**Habit to watch:** <the question (1-7) that caught the most, in one line>
```

Leave out a section that would be empty, except **Verdict** and **Minimal plan**. Below the block, list the evidence for each cut or reuse as `file:line` bullets, nothing more.
