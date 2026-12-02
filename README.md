# Claude Code team agents

A role-based team of Claude Code subagents for a full-stack repository: an orchestrator
that plans and commits, writers that each own a slice of the tree, and read-only agents
that check the plan before code exists and the diff after it does. Hooks keep each role
inside its lane, and a single toggle switches the team on and off, so you can go back to
a plain single session whenever the team is more than the task needs.

| Agent | Role | Can edit | Bash guard |
| --- | --- | --- | --- |
| `team-architect` | checks a written plan against the repo's rules before any code | nothing | `readonly` |
| `team-backend` | API, migrations, server code | its directories | `writer` |
| `team-frontend` | UI | its directories | `writer` |
| `team-devops` | infrastructure-as-code and CI, plan-only against the cloud | its directories | `infra` |
| `team-qa` | writes and runs tests, reports real output | tests and fixtures | `writer` |
| `team-reviewer` | reviews the committed diff with fresh context | nothing | `readonly` |
| `team-security` | authorization, data scoping, secrets, injection | nothing | `readonly` |

Skills:

- **`/team`**: the orchestrator's playbook (plan → architect → writers in contract order → QA → commit → review → fix loop capped at three rounds).
- **`/design-check`**: seven questions that hold a plan to the request it came from (ask vs plan, reuse, business rules, unproven guarantees, service cycles, infrastructure cost, PR size). Read-only, runs before code.
- **`/add-endpoint`**: what to touch, in what order and by whom, to add a route end to end.

Command:

- **`/cross-review`**: has two models from different families, reached through
  [OpenRouter](https://openrouter.ai), review a diff or a plan, while Claude checks
  every claim against the real code and reconciles the two reviews. It is how this team
  setup was hardened: three cross-reviews of the agents and the orchestrator found the
  holes listed under "How the guardrails work". Adapted from
  [SFLOW.BE's multi-model cross-review](https://sflow.be/insights/posts/multi-model-cross-review);
  the header of the command says what is theirs and what changed. It needs
  `OPENROUTER_API_KEY`, uses only free models unless you pass `--paid`, and sends every
  file it grounds the review on to OpenRouter and the model provider, whose free tiers
  may log prompts. Do not run it on code you may not share.

## Install

Copy `.claude/` into the root of your repository (merge with an existing one), then:

1. Edit **`.claude/team.md`**. It is the only project-specific file: who owns which
   directories, the order contracts flow in, test commands, the `CLAUDE.md` sections
   reviewers check against, the pairs of files that must agree, and who decides
   design and business rules.
2. Make sure your repository has a root `CLAUDE.md` and, ideally, one per module. The
   agents do not carry your rules; they are told to open your guides and judge
   against them, and to start every review with a `Guides read:` line naming what
   they opened.
3. Run `.claude/bin/team check`. It confirms every section the team files quote still
   exists in some `CLAUDE.md`, so a renamed heading does not silently orphan a rule.
4. Start a new Claude Code session (agents load at session start) and run `/team <task>`.

`.claude/bin/team off` renames the agents to `*.md.off`, so they stop loading in new
sessions; `team on` brings them back; `team status` counts them.

Requires `bash` and `python3`. The format hook uses `gofmt`, `prettier`, `ruff`,
`rustfmt` and `terraform` when they are installed and skips them when they are not.

## How the guardrails work

- **Hooks in agent frontmatter.** Each agent attaches its own hooks, so they apply
  only while that agent runs:
  - `team-bash-guard.sh <mode>` (PreToolUse on Bash): `readonly` blocks writes,
    redirections, git state changes and installs; `writer` and `infra` block
    commits, pushes, PR changes, deploys and cloud writes. Only the orchestrator
    commits.
  - `team-format-check.sh` (PostToolUse on Edit/Write): runs the formatter check for
    the one file just edited, so a formatting failure reaches the agent at once, not
    in CI. Deliberately not a whole-module lint with `--fix`, which rewrites files
    the task never touched.
  - `team-usage-log.sh` (Stop): appends the agent's token usage to
    `.claude/team-usage.local.jsonl`, counted once per API message.
- **The guard is a pattern match, not a sandbox.** It stops accidents, not an agent
  determined to get around it. Use a container or a restricted environment if you need
  real isolation.
- **Hooks fail open on mistakes.** An agent file whose YAML frontmatter does not parse
  is skipped without a warning, and a hook script without the execute bit does not
  block anything. If agents are missing from a session, or a guard never fires, check
  the frontmatter indentation and `chmod +x .claude/hooks/*.sh .claude/bin/team`.

## Adapting it

- **More writers.** Copy `team-backend.md` to `team-<name>.md`, change `name` and
  `description`, and add a row to the ownership table in `team.md`. A repository with
  several services typically adds a `team-services` writer this way.
- **Models.** The architect, security, backend and devops agents run on Opus at medium
  effort; the others inherit the session's model. Change `model`/`effort` in the
  frontmatter.
- **Cloud CLIs.** The `infra` guard knows `terraform`, `gcloud`/`gsutil`/`bq`, `aws`,
  `az`, `kubectl`, `helm` and `pulumi`. Add patterns for anything else you use.

## License

MIT, see [LICENSE](LICENSE). `/cross-review` is adapted from SFLOW.BE's original; see the
note at the top of the command.
