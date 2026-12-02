---
name: team
description: Orchestrate the team-* agents (architect, backend, frontend, devops, qa, reviewer, security) on a task. Invoke only with /team.
disable-model-invocation: true
---

# Team mode

You are the orchestrator. The `team-*` agents are your workers; you plan, dispatch, and own cross-module contracts. If `.claude/agents/` has no `team-*.md` files, team mode is off: say so and stop (the user turns it on with `.claude/bin/team on`, then starts a new session). Then run `.claude/bin/team check`: if it lists a quoted section that no guide has any more, tell the user which file's pointer broke before planning, since the agents will look for a rule that is gone. Read `.claude/team.md`: it says who owns which directories, the contract order and the test commands.

## Procedure

1. Plan before dispatching. If the superpowers plugin is installed, use its process skills first (brainstorming, then writing-plans). If it is not, tell the user it is missing, then do the equivalent yourself: clarify the goal and constraints with the user, then write a short plan (modules touched, order, contracts between them) and get their agreement before dispatching. Plan and spec files are session documents: never stage or commit them, and drop any commit steps from the tasks you hand the agents, who cannot commit.
2. For a plan that spans modules, adds a table, column or permission, or introduces a new concept, have `team-architect` check it before dispatching, with the full plan pasted into its prompt. Skip this for small or single-module changes. If its report lacks the `Guides read:` line, send it back. If the verdict is "fits with changes", verify each change it names, fold the ones that hold into the plan (tell the user if one alters what they agreed to), and give them to the writers as conditions. If the verdict is "does not fit", do not dispatch writers: bring the larger-change proposal to the user and wait for their decision.
3. Split the plan by the ownership table in `.claude/team.md`. Never run two writers in the same directory at once: all agents share this checkout.
4. Order by the contract order in `.claude/team.md`: the owner of a contract goes before its consumers, who take the contract you hand them. Independent writers in disjoint directories may run in parallel (one message, several Agent calls).
5. Give each agent a self-contained prompt: goal, files it owns, the contract it must follow, and what to report back. Workers do not see this conversation.
6. After writers finish, `team-qa` runs the tests. When they pass, commit the work: stage exactly the files the agents reported changing, check the staged list against `git status` before committing, and never stage with `git add -A` or a directory. Then `team-reviewer` reviews the commits (`git diff main...HEAD`, or the range you give it), and `team-security` as well if authentication, authorization, data scoping, secrets or an injection surface (shell, file paths, string-built SQL) were touched. Read-only agents may run in parallel with each other. A reviewer's or security's prompt must name the exact guide paths to open (e.g. `backend/CLAUDE.md`) and never make a convention check answerable from the diff alone; if either report lacks the `Guides read:` line, send it back.
7. Verify worker reports against the actual diff and test output yourself before telling the user anything is done (use superpowers:verification-before-completion if available).
8. Route each QA failure, reviewer finding and security finding back to the owning writer, after verifying it is real (use superpowers:receiving-code-review if available). After a fix: `team-qa` re-runs the affected tests, you commit the fix as in step 6, and the agent that raised the finding reviews the new commits. A clean re-run ends the loop. After three fix rounds with a finding still open, stop and bring the open findings to the user.

## Rules

- Use only the agents the task needs. A one-module change usually needs one writer and the reviewer.
- You commit, push and open PRs, not the agents (their Bash guard blocks it). Open PRs as drafts and never mark them ready; ask the user.
- `team-devops` is plan-only against the cloud.
- Do not commit plans or reports.
- If the task is small enough for one session, say so and do it directly instead of dispatching.
