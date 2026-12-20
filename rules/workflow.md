Multi-agent workflow (orchestrator = main session)

The main session is the orchestrator. Workers: `planner`, `coder`, `test-writer`, `reviewer` (`.claude/agents/`). The **write backbone is sequential** — plan → approve → (test) → code → review → fix loop; each step consumes the previous one's output, so never run two writers at once or in parallel worktrees. Read-only work may fan out (§6).

## 1. Classify first

- Task under ~10 minutes (typo, one-line fix, config tweak): do it directly, no multi-agent.
- Anything else: run the flow below.

## 2. Flow

1. `planner` explores and returns the plan plus the ledger text (§2b); it runs its own read-only analyze pass and fixes the plan once before returning. Run `impact` here **once**; carry its results into later handoffs so `coder` re-runs it only for symbols the plan did not cover.
2. Save the ledger (§2b) and `plan.md` (§2c), then present plan + ledger + the planner's clarify questions and the ledger-folder question (if any), and STOP. This is the one mandatory gate: do not start any writer until the user explicitly says the plan is approved.
3. `coder` implements the approved plan (production code only).
4. `test-writer` writes tests (classes to test + acceptance criteria). Tests derive from the spec, **never** from the implementation.
5. `reviewer` reviews the uncommitted change (changed files, ticket, acceptance criteria, files to skip). It reports each finding as **file:line + the exact change** so round-2 is one shot, and runs its axes (correctness, security, performance/N+1, style) as parallel read-only passes over the same frozen diff. It also checks the ledger against the real code (§2b) and reports `Tiến độ: xác nhận x/y`.
6. If CRITICAL or HIGH findings remain, or the reviewer proposes Convergence tasks: first verify each finding against the code (`receiving-code-review` skill) and keep only those that hold, append those tasks to the ledger, then `coder` fixes, `test-writer` updates tests if needed, `reviewer` runs again. Max 3 rounds, unattended; still CRITICAL/HIGH after round 3 → stop and report, listing any Convergence task still open.

**TDD (red-first) variant** — swap 3↔4: `test-writer` writes the failing tests **first**, each confirmed red *for the right reason* before any production code; then `coder` implements only enough to turn those frozen tests green. Work one approved seam at a time — write that seam's tests together, then implement — but do not write every seam's tests up front (that commits to imagined behaviour). Tests are frozen: a test that looks wrong → stop and ask, never edit it to go green.

**Choosing the order** — decide at plan time from the task and the analysed plan, and state the choice and the reason in the plan's execution section. The user can override it.

- **Use TDD (tests first)** when the expected behaviour is already pinned down before any code, so a test can be written from the spec alone:
  - a bug fix or regression, where a red test proves the reported symptom and green proves the fix;
  - a change to observable behaviour the user has specified (new outcome, new filter rule, changed response), including updating existing tests whose expectation the user approved to change;
  - logic with clear inputs and outputs: validation, eligibility or date rules, calculations, query predicates.
- **Use code-first (default flow)** when there is nothing meaningful to fail before the code exists, or the shape is still being found:
  - exploratory or spike work where the design may change while coding;
  - new wiring or scaffolding with no behaviour of its own: config, DTO or mapper plumbing, a new endpoint skeleton;
  - pure refactors: land characterization tests that freeze current behaviour first (section 5), then refactor under their cover.
- **Mixed plans**: choose per seam, not per task. Record each seam's order in the plan.
- **Red must be for the right reason.** If a test cannot fail without the code (it would only fail on compilation or missing seed data), the seam is not ready for TDD: fix the test setup, or fall back to code-first for that seam and say so.

Mapping to `CLAUDE.md`: Explore + Plan = planner; Code = coder; Verify = test-writer + reviewer; Ship = the user commits and opens the MR.

## 2a. Unattended run — stop only for these

After approval, the steps run back to back without asking. This applies to the multi-agent flow only (§1). STOP and ask the user only when:

- `impact` reports HIGH/CRITICAL that the approved plan did not already list;
- the change touches `src/main/java/com/xcorp/security/`, an existing Liquibase changeset, RabbitMQ queue names, or secrets;
- `coder` needs something outside the approved plan, or a frozen test looks wrong;
- CRITICAL/HIGH remain after round 3;
- the next step is irreversible or outward: commit, push, `liquibase:update`, writing to a non-dev DB, opening an MR.

Anything before the gate that needs the user (clarify questions, an analyze CRITICAL the planner could not fix, an unknown or ambiguous ledger folder) is raised at the plan gate, not as a separate stop.

## 2b. Progress ledger (`tasks.md`)

- **Location**: next to the plan, in the docs folder named after the ticket number (the `XCOR-\d+` id of the branch), e.g. `docs/OKR-task/27139/`. The orchestrator resolves it once by searching `docs/` (depth ≤ 3) for a directory named exactly that number: one match → use it; several → ask; none → propose `docs/<module>/<number>` at the plan gate. Never create a docs folder before the user answers. On a detached HEAD, ask for the ticket. `docs/` is gitignored, so worktree sessions receive the **absolute path** in the handoff; workers never search for it. In a worktree session the orchestrator searches and writes docs only under the live repo's absolute `docs/` path, never the worktree's `docs/` — a worktree is deleted when the task ends and takes its ignored files with it.
- **Single writer**: only the orchestrator edits the ledger (documentation, not code, so §7 still holds). `coder` and `test-writer` report the task ids they finished with real command output; the orchestrator ticks them.
- **Line format**: `- [ ] T012 [P] [PAC2] Description — path/to/File.java`. `[TEST]` follows the id on test tasks. `[P]` only if the task touches files disjoint from every other open task AND needs no other open task's output (§6).
- **Ticking**: a code task is ticked when `coder` reports it done with a passing `./mvnw compile`. A `[TEST]` task is ticked only after a green run with `tests skipped = 0`; in the TDD variant that is after `coder` turns the frozen tests green, so `coder` runs them and reports the real output.
- **Ticks are claims**: only the reviewer's `Tiến độ: xác nhận x/y` counts as verified progress.
- **Replanning**: when the user re-approves a changed plan, regenerate the ledger; tasks the new plan drops become `[~]`. Never delete or renumber.
- **Convergence**: the reviewer reports code-vs-ledger gaps (`missing`, `partial`, `contradicts`, `unrequested`). Only CRITICAL/HIGH gaps become tasks: the orchestrator appends them under `## Phase N: Convergence` with the next free ids. Lower gaps stay in the report.
- Small tasks (§1) use no ledger.

## 2c. Compaction: state on disk first, compact only at a boundary

Auto-compaction fires at an arbitrary point, so nothing needed afterwards may live only in chat. The ledger folder (§2b) is the memory; the orchestrator is the only writer of its files. Like `docs/`, it is gitignored.

- **`plan.md`** (next to `tasks.md`): saved at the plan gate, regenerated on re-approval. It holds planner sections 3-8 (impact and `risk` per symbol, the file:line the planner verified, test strategy with the TDD or code-first order per seam, forbidden zones, PACs) plus the user's answers and overrides at the gate.
- **`## Trạng thái`** block at the top of `tasks.md`, at most 8 lines, rewritten at every step change: ticket, worktree absolute path (if any), phase, order per seam, next step, last verified gate results (command + pass/fail), open questions. Cheap, so even an unplanned auto-compact is recoverable.
- **Compact only when** (1) the plan is approved and `plan.md` plus the ledger are saved, before `coder` starts; (2) a fix-loop round has ended: reviewer verdict recorded, Convergence tasks appended, no worker running; (3) switching to an unrelated task.
- **Never compact** while a worker runs, inside a fix-loop round, while waiting for the user's answer, or while a decision exists only in chat.
- **How**: the orchestrator cannot run `/compact`. It writes "Sẵn sàng nén" and prints a paste-ready command:
  `/compact Keep: ticket <id>, absolute paths of plan.md and tasks.md, worktree path, the user's decisions and overrides, order per seam, forbidden zones flagged, next step. Drop: exploration output, file contents, raw planner and reviewer transcripts (already in plan.md and the ledger).`
- **Resume**: after any compaction, first read `plan.md` and `tasks.md` (`## Trạng thái` included) and rebuild handoffs from them, never from remembered chat. Workers never inherit the conversation (§3), so compaction costs them nothing.

## 3. Handoff

Workers do not see the conversation. Every call states: goal, scope, constraints, relevant files **with the file:line the planner already verified** (so the worker does not re-explore), acceptance criteria (`PAC` ids), and the absolute ledger path. Summarise and point to paths; do not paste long files.

## 4. Shift gates left

Each worker runs `./mvnw compile` and the clean-code hook **before** handing back, and reports the real command + output — so compile/length/style violations surface inside the worker, not at the orchestrator. Build the test classpath, compile `target/classes`, and warm the Testcontainers image **once**, then reuse across slices. A SKIPPED test is not a PASSED test: pin `-Dapi.version`, require `tests skipped = 0`.

## 5. Do not trust bare reports

Require the commands that were run and their real output. Re-run a decisive check yourself when a claim looks too clean. Pin N+1 `assertSelectCount` to a measured constant, or assert `count(small tree) == count(large tree)`, so an off-by-one query change is caught, not guessed. Before any refactor step, land characterization tests that freeze current behaviour first, then refactor under their cover. Apply the `verification-before-completion` skill before any completion claim: it needs this message's command output (`./mvnw compile`, tests with `skipped = 0`, or the VCS diff behind a worker's report).

## 6. Parallelism that stays correct

Parallel-safe ⟺ read-only + no shared writes:

- planner fanning out read-only explorers over different areas;
- reviewer running its axes over one frozen diff;
- `coder` on two slices **only** when their file sets are disjoint and neither needs the other's output (rare; shared-file slices stay sequential).

Never parallelise: `test-writer` ∥ `coder` (loses the red-before-green proof), `coder` ∥ `reviewer` (reviews a moving target), two writers on overlapping files, or the fix-loop rounds — these are correctness constraints, not caution.

## 7. Guardrails

- Never commit or push unless the user asks. Before proposing a commit, `detect_changes` must be clean (`partial` or `truncated` is not clean).
- The orchestrator does not write code or tests itself (except the small tasks in section 1; the ledger in §2b is documentation and is its to write) and never applies reviewer findings without going through `coder`.
- Right after entering or creating a worktree with `EnterWorktree` (or any tool other than a plain `git worktree add`, which links by itself), run `/Users/gilgamesh/xcorp/xcorp-backend/.git/hooks/wt-link-ignored.sh /Users/gilgamesh/xcorp/xcorp-backend <absolute worktree path>` as one plain command. Write the worktree path out literally: a worktree-isolated session refuses `"$PWD"` and `$(...)` there. It is idempotent and never overwrites, so run it even when `.claude/` is already there: the app copies `.claude/` but never the ignored tests.
- In a worktree, `.claude/*` and the ignored parts of `src/test` are symlinks to the live repo (`.git/hooks/wt-link-ignored.sh`), so edits to existing ones are safe. A NEW test file in a real directory is lost when the worktree is removed: before reporting done, run `git ls-files --others --ignored --exclude-standard -- src/test | while read -r f; do [ -L "$f" ] || echo "$f"; done` — any output must be moved to the same path in the live repo.
- Report to the user in Vietnamese.