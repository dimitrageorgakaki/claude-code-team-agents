---
description: Cross-review the current diff (or a target artifact) with two OpenRouter models, grounded against real code, then reconcile findings.
argument-hint: "[target file/dir, or omit for the working-tree diff] [--parallel] [--three] [--apply] [--paid]"
allowed-tools: Bash, Read, Edit, Glob, Grep
---

<!--
Adapted from SFLOW.BE's /cross-review command
(https://sflow.be/insights/posts/multi-model-cross-review): the conductor that verifies
every claim, the reviewer prompt shape, the sequential relay with a primed second
reviewer, jury mode, the restricted --three reviewer and the reconciled summary are theirs.
Changed here: reviewers reached through OpenRouter with the grounding files inlined,
free-only by default and enforced by a price check (--paid to lift it), and two
disjoint model pools so the two reviewers are always different models.
-->

You are the **conductor** of a multi-model review. You will have two models reached
through **OpenRouter** — reviewer 1 (`$CROSS_REVIEW_MODEL_1`) and reviewer 2
(`$CROSS_REVIEW_MODEL_2`) — review a piece of work, then you reconcile their findings
against the real code. You are the hub and the fact-checker — the reviewers never
talk to each other; everything passes through you, and **you verify every claim
against ground truth before accepting it.**

## Arguments

`$ARGUMENTS`

Parse them:
- A **path** (file or dir) → that artifact is the review target (a spec, a plan, a module).
- **No path** → the target is the current working-tree diff (`git diff` + staged + untracked).
- `--parallel` → run both OpenRouter reviewers concurrently on the *same* prompt (jury mode) instead of the default sequential relay.
- `--three` → add a fresh Claude reviewer with the explicit tool and MCP restrictions below, not default permissions.
- `--apply` → after reconciling, apply the P0/P1 fixes you and the reviewers agree on. Default is review-only (do not edit).
- `--paid` → allow paid OpenRouter models. **Default is free-only**: each reviewer gets a pool
  of free models, and the preflight refuses any model whose price is not zero. `--paid` lifts
  that refusal and switches the defaults to `openai/gpt-5.5` (reviewer 1) and
  `google/gemini-3.1-pro-preview` (reviewer 2).

## Step 0 — Preflight

**The two reviewers are always different models**, and by default from different families.
Each reviewer gets a *pool*: a comma-separated list of model ids, tried in order. The
preflight builds the two pools so they share no model and no author prefix (`nvidia/…`,
`google/…`), and the runner refuses any answer from a model outside its own pool — so however
OpenRouter falls back, reviewer 1 and reviewer 2 cannot land on the same model.

Without `--paid`, the pools are every free text model with at least a 200k context and 16k
output tokens, grouped by author and dealt to the smaller pool, largest family first.
`CROSS_REVIEW_MODEL_1` / `_2` pin a reviewer's pool instead (one id or a comma list); a
pinned pool must still be free without `--paid`, and must not overlap the other one. With
`--paid`, the unpinned defaults are `openai/gpt-5.5` and `google/gemini-3.1-pro-preview`.

```bash
mkdir -p .cross-review
PAID=0   # 1 if --paid was passed
[ -n "$OPENROUTER_API_KEY" ] && echo "✓ OPENROUTER_API_KEY" || echo "✗ OPENROUTER_API_KEY MISSING"
command -v claude >/dev/null && echo "✓ claude" || echo "✗ claude MISSING"
curl -s https://openrouter.ai/api/v1/models | python3 -c '
import json, os, sys
paid = sys.argv[1] == "1"
models = {m["id"]: m for m in json.load(sys.stdin)["data"]}
author = lambda i: i.split("/")[0]
def is_free(i):
    p = models[i].get("pricing", {})
    return p.get("prompt") == "0" and p.get("completion") == "0"
pins = [os.environ.get("CROSS_REVIEW_MODEL_1"), os.environ.get("CROSS_REVIEW_MODEL_2")]
if paid:
    pins = [pins[0] or "openai/gpt-5.5", pins[1] or "google/gemini-3.1-pro-preview"]
pools = [p.split(",") if p else [] for p in pins]
for i in sum(pools, []):
    if i not in models: sys.exit(f"✗ UNKNOWN MODEL {i}")
    if not paid and not is_free(i): sys.exit(f"✗ PAID MODEL {i} (pass --paid to allow it)")
if set(pools[0]) & set(pools[1]): sys.exit("✗ the two pinned pools share a model")
taken = {author(i) for i in sum(pools, [])}
families = {}
for m in models.values():
    i, top = m["id"], m.get("top_provider") or {}
    if (is_free(i) and author(i) != "openrouter" and author(i) not in taken
            and m.get("architecture", {}).get("output_modalities") == ["text"]
            and (m.get("context_length") or 0) >= 200_000
            and (top.get("max_completion_tokens") or 0) >= 16_000):
        families.setdefault(author(i), []).append(i)
open_slots = [n for n in (0, 1) if not pins[n]]
for ids in sorted(families.values(), key=len, reverse=True):
    if open_slots:
        pools[min(open_slots, key=lambda n: len(pools[n]))].extend(ids)
if not all(pools): sys.exit("✗ could not fill two disjoint free pools")
for n, pool in enumerate(pools, 1):
    print(f"CROSS_REVIEW_MODEL_{n}=" + ",".join(pool))
' "$PAID" > .cross-review/models.env && cat .cross-review/models.env
```
The pools are written to `.cross-review/models.env`; every later runner call sources it, since
shell state does not persist between Bash calls. Show the user both pools.

If the key is missing, stop and tell the user to export `OPENROUTER_API_KEY`. If the
preflight exits with `✗` (an unknown or paid model, overlapping pins, or not enough free
families), stop and report it — never guess a replacement id or call a model it refused, so a
default run can never spend credits. `--three` silently degrades to 2 if `claude` is absent.

Two things to tell the user before the first free call:
- Free endpoints are run by providers that may log prompts and train on them, and they only
  respond if the account's OpenRouter privacy settings allow that. Everything in `files.txt`
  goes to them, so confirm the user is fine sending this code there.
- Free models are rate-limited (requests per minute and per day) and their context windows are
  often smaller; a 429 means wait or retry later, and a context error means trim `files.txt`.

The scratch dir for prompts + captured reviews is `.cross-review/`, created above. Inside a
repo, make sure it is git-ignored (these are artifacts, not source); outside one, run the
command from a `mktemp -d` dir and tell the user the path.

## Step 1 — Establish the review target and the grounding file list

The single most important thing that makes this work: **reviewers must read the real
code, not just the artifact's claims about itself.** Build an explicit "What to read" list.

- **Diff mode:** capture the diff to `.cross-review/diff.patch` (`git diff HEAD` plus untracked files shown via `git status`). The grounding list = every file the diff touches, **plus** their nearest tests, the module's `__init__`/entrypoint, and any `CLAUDE.md`/`DECISIONS.md`/config the changed code depends on. Read these yourself first so you can fact-check later.
- **Artifact mode:** the target file is the thing under review. The grounding list = the spec/plan itself **plus** the actual code it makes claims about (function signatures, return shapes, parsers, data contracts, tests, project conventions). Skim them yourself first.

Keep the grounding list concrete: real paths, and a one-line note on *why each matters*
(e.g. "the dataclasses crossing the DTO boundary", "what the preloaded workspace points at").

**OpenRouter reviewers cannot open files.** They see only what is in the request, so the
grounding list is not a reading list for them — it is what you paste in. Write it to
`.cross-review/files.txt`, one path per line (the diff patch or target artifact first); the
runner below inlines each file's contents after the prompt. Keep it tight: whole files for
what the change touches, and only the relevant parts of large neighbours (extract those into
`.cross-review/excerpt-*.txt` and list the excerpt instead). Never list secrets, `.env` files
or credentials — everything in the list is sent to OpenRouter and the model provider.

## Step 2 — Write the reviewer prompt (reviewer 1)

Write `.cross-review/reviewer1-prompt.txt`. Use this structure (it is distilled from prompts
that have caught real P0 bugs — keep the shape):

```
You are a senior staff engineer doing a critical, opinionated review of
<the target>. Be direct. Do not just praise it.

## What is attached
The files below are appended to this message, each under a `=== FILE: <path> ===` header.
1. <the target — the thing under review>
2. <each grounding path, with a one-line "why this matters">
   ...use the ACTUAL code to ground your review in reality, not the
   artifact's claims about itself. If you need a file that is not attached,
   say which one under Open questions rather than guessing its contents.

## What to look for
- Internal contradictions / ambiguity in the artifact
- Misalignment with the real codebase — claims that don't match actual
  function signatures, return shapes, invariants, error types, file layout
- Architecture that will hurt later — over/under-engineering, premature
  optimisation, deferred-but-load-bearing decisions
- Missing risks — fragility, security, performance, concurrency, caching
  invalidation, restart/partial-failure semantics, offline behaviour
- Scope realism — is the "small change" actually small?
- Anything it is silent on that it shouldn't be

Cite file paths and line numbers. Be concrete about pushback.

## Output format
- **Strengths** — 2-3 bullets
- **Concerns** — ranked P0 / P1 / P2.
  P0 = ship-blocking / wrong enough to rewrite the approach.
  P1 = fix before this lands. P2 = nice-to-fix.
- **Suggested edits** — quote the offending passage, propose the replacement.
- **Open questions** — what a senior reviewer wants answered before sign-off.
```

Tailor the persona line and the "What is attached" list to *this* target. Fill in real paths.

Run it through OpenRouter. Write the runner once to `.cross-review/openrouter.py` (stdlib
only — no `jq` or SDK needed):

```python
import json, os, sys, urllib.request
pool_arg, prompt_path, files_path, out_path = sys.argv[1:5]
pool = [m for m in pool_arg.split(",") if m]
parts = [open(prompt_path).read()]
for path in filter(None, (l.strip() for l in open(files_path))):
    try:
        parts.append(f"\n=== FILE: {path} ===\n{open(path, errors='replace').read()}")
    except OSError as e:
        parts.append(f"\n=== FILE: {path} === (unreadable: {e})")
messages = [{"role": "user", "content": "\n".join(parts)}]
errors = []
for k in range(0, len(pool), 3):  # OpenRouter accepts at most 3 ids in `models`
    chunk = pool[k:k + 3]
    payload = {"messages": messages, "models": chunk} if len(chunk) > 1 else {"messages": messages, "model": chunk[0]}
    req = urllib.request.Request(
        "https://openrouter.ai/api/v1/chat/completions", data=json.dumps(payload).encode(),
        headers={"Authorization": f"Bearer {os.environ['OPENROUTER_API_KEY']}",
                 "Content-Type": "application/json", "X-Title": "cross-review"})
    try:
        resp = json.load(urllib.request.urlopen(req, timeout=600))
    except urllib.error.HTTPError as e:
        errors.append(f"{chunk}: HTTP {e.code}: {e.read().decode()[:500]}"); continue
    except (urllib.error.URLError, TimeoutError) as e:
        errors.append(f"{chunk}: {e}"); continue
    if "error" in resp or not resp.get("choices"):
        errors.append(f"{chunk}: {resp.get('error', 'no choices')}"); continue
    used = resp.get("model")
    if used not in pool:  # the guarantee: never accept a model outside this reviewer's pool
        sys.exit(f"OpenRouter answered with {used}, outside this reviewer's pool {pool}")
    open(out_path, "w").write(resp["choices"][0]["message"]["content"] or "")
    u = resp.get("usage", {})
    print(f"{used}: {u.get('prompt_tokens')} in / {u.get('completion_tokens')} out -> {out_path}")
    sys.exit(0)
sys.exit("every model in the pool failed:\n" + "\n".join(errors))
```

```bash
. .cross-review/models.env
python3 .cross-review/openrouter.py "$CROSS_REVIEW_MODEL_1" \
  .cross-review/reviewer1-prompt.txt .cross-review/files.txt .cross-review/reviewer1-review.md
```

Run it with a Bash timeout of 600000 ms; tell the user this usually takes 1-5 minutes. The
runner prints the model that answered — record it for the summary. If every model in the pool
fails, it prints each error: on 429s wait and rerun; on context length, trim `files.txt` (excerpts instead of whole files) and rerun — do not
silently drop the target itself. Then read `.cross-review/reviewer1-review.md`.

## Step 3 — Verify reviewer 1's findings, then revise

**Do not blind-apply.** For each non-trivial concern reviewer 1 raised, check it against the
real code yourself (Read/Grep the signatures, dataclasses, tests it cited). State
explicitly which claims you verified, which you couldn't, and which were wrong. Only
verified findings graduate to the reconciliation. If `--apply`, fold verified P0/P1 fixes
into the artifact now and note them.

## Step 4 — Second reviewer, primed to beat the first

Write `.cross-review/reviewer2-prompt.txt` — **same structure, but prime it as the second
pair of eyes.** This priming is what makes reviewer 2 additive instead of redundant:

```
Important: this <target> was already reviewed once by a different LLM, and has
been revised in response. You are a SECOND pair of eyes — your job is to find
what the first reviewer MISSED. Do not repeat findings already addressed.
Hunt for blind spots: concurrency, caching invalidation, restart semantics,
partial-failure modes, race conditions, cross-section contradictions,
feasibility traps that look fine on paper but break against the real data.
```
Keep the same attached grounding list (if `--apply` revised the target, the runner picks up
the revised file automatically) and the same P0/P1/P2 output format, plus a
**"Verifications I did"** section (which attached lines ground each concern).

```bash
. .cross-review/models.env
python3 .cross-review/openrouter.py "$CROSS_REVIEW_MODEL_2" \
  .cross-review/reviewer2-prompt.txt .cross-review/files.txt .cross-review/reviewer2-review.md
```

Reviewer 2 runs on its own pool, which shares no model (and by default no family) with
reviewer 1's, so it cannot repeat reviewer 1's model. Name both answering models in the
summary.

Then verify reviewer 2's net-new findings against the code the same way (Step 3 discipline).

### `--parallel` variant (jury mode)
If `--parallel` was passed, skip the priming. Run both models **concurrently** on the
*identical* prompt and files (background the first runner call, foreground the second), then reconcile by treating
**agreement as signal**: a concern both raise is high-confidence; a concern only one raises
is a coin-flip you must adjudicate by reading the code. Useful for grading/scoring-style work
where you want independent votes rather than a relay.

### `--three` variant
Run a fresh Claude as a tie-breaker or blind-spot catcher. Default permissions are
permission-based, not read-only; existing allow rules can permit actions. Restrict
the review invocation explicitly:
```bash
cat .cross-review/claude-prompt.txt \
  | claude -p --permission-mode plan --tools "Read,Glob,Grep" \
      --strict-mcp-config --mcp-config '{"mcpServers":{}}' \
      --output-format text > .cross-review/claude-review.md
```

This limits built-in tools to file reads and searches and loads no MCP servers.
It is not an OS-level filesystem or network sandbox. Review effective settings,
plugins and hooks before launch. The process retains its host permissions and
sends context to the model provider. Use a separate environment with restricted
mounts, scoped credentials and network controls when stronger isolation is needed.
If the installed CLI does not support these restrictions, report the Claude
reviewer as unavailable rather than falling back to an unrestricted invocation.

References:
- https://code.claude.com/docs/en/permissions
- https://code.claude.com/docs/en/cli-reference
- https://code.claude.com/docs/en/devcontainer

## Step 5 — Reconcile and report

Produce a single reconciled summary (and write it to `.cross-review/SUMMARY.md`):

- **Verdict:** APPROVE / APPROVE WITH CHANGES / REVISE.
- **Confirmed findings**, ranked P0/P1/P2, each tagged with who raised it
  (`[<model 1 id>]` `[<model 2 id>]` `[both]` `[claude]`) and **your verification status**
  (✅ verified against code / ⚠️ plausible, unverified / ❌ wrong — reviewer was mistaken).
- **Agreements vs disagreements:** where the models converged (trust more), and where they
  conflicted (your adjudication, with the code evidence that decided it).
- **Applied** (if `--apply`): what you changed and why. **Rejected:** findings you dropped, with the reason.
- **Open questions for the user** — the genuine judgment calls a human should answer.

Keep your own voice as arbiter throughout: the external models are a **source of hypotheses**;
you are the one who checks them against ground truth. Never present an unverified reviewer
claim as fact.

## Cost note
Each OpenRouter reviewer is billed per token on the user's OpenRouter account, and because
the grounding files are inlined, a review costs the whole attached context per model — report
the token counts the runner prints. This is an **opt-in gate** for
specs, plans, and meaningful diffs — not something to run after every edit.
