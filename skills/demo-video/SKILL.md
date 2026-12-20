---
name: demo-video
description: |
  Record scripted, captioned demo / walkthrough / QC-evidence videos of a web app UI with Playwright on a real
  running stack: fake red cursor, captions in any language, multi-actor side-by-side (admin desktop + staff phone),
  then merge all clips into ONE review video with title cards. Use when the user asks to "quay video", "record a demo",
  "video demo tính năng", "quay lại luồng này", "video cho leader/QC review", "ghép video", "walkthrough video",
  "screen recording of feature X", or to turn FR/acceptance criteria into watchable evidence. Works for any web app,
  not tied to one project. Not for native/mobile apps (use orca-computer-use) or for a single screenshot.
---

# demo-video

Turns "show me feature X working" into a repeatable set of `.ts` specs that each produce one short mp4, plus a
catalog and an optional merged review video. Everything is scripted, so a bad take is re-recorded, not re-done by hand.

## Workflow

1. **Scope (ask only what you cannot resolve).** What to record (feature, FR ids, acceptance criteria), which roles
   act, the UI language vs caption language (default: UI as is, captions in the user's language), whether destructive
   actions (reset, lock, delete) are allowed on this environment.
2. **Preflight.** The stack must be running and reachable: `curl -sI $BASE_URL`. Find test accounts (git-ignored file
   or env; never print or commit passwords). Start servers with the Bash tool's `run_in_background` — processes
   started with `nohup` can die between turns. Ignore a failing health endpoint if login and the pages work.
3. **First run: choose the videos folder (STOP and ask).** Run `node ~/.claude/skills/demo-video/scripts/setup.mjs --show-home`
   (Windows: `node %USERPROFILE%\.claude\skills\demo-video\scripts\setup.mjs --show-home`). If it prints a path, that
   is the user's saved choice: use it, do not ask again. If it prints `NOT_SET` (exit 2), **do nothing else yet**: ask the user
   with AskUserQuestion where to save all demo videos. Options: `~/demo-videos` (Recommended; `C:\Users\<you>\demo-videos`
   on Windows), the OS video folder (`~/Movies/demo-videos` on macOS, `%USERPROFILE%\Videos\demo-videos` on Windows), and
   Other (custom path). Never pick a folder for them. Run step 4 with the answer as `--home <dir>`; it is saved in
   `~/.demo-video/config.json` and reused for every later project. The user can change it any time by re-running with a new `--home`.
4. **Set up the workdir** (once per project): `node ~/.claude/skills/demo-video/scripts/setup.mjs <project> [--home <dir>]`.
   Add `--node-modules <dir>` to reuse an existing Playwright install; otherwise it reuses the one resolvable from the
   current folder or installs it. It copies `support/{stage,compose,merge,sync-test,probe}.ts`, `sheet.mjs`, a `project.ts` and a spec
   template, writes `.gitignore` (`out/`), and installs chromium. Then edit `support/project.ts`: base URL,
   roles → accounts, `login`, `hideCss`. Needs Node ≥ 22.6 (`--experimental-strip-types`) or ≥ 23.6, and ffmpeg on PATH.
5. **Plan.** Write `PLAN.md`: a table `video → feature/FR → actors → required data state`. One video = one story,
   30–60 s, named `Vnn-topic`. Group by user journey, not by FR number; list what you will NOT cover.
6. **Data setup is separate from recording.** Seed/reset with scripts, API calls, DB tools or `scene(..., {record:false})`;
   the tape starts only after the app is in the state the story needs. A story that depends on state a previous video
   destroys (lock, reset) goes last or gets its own reset step.
7. **Probe before scripting.** Selectors guessed from memory fail. Run `node support/probe.ts <path> [who]` — it signs
   in (if `who` given), opens the page, and dumps every interactive element's tag/role, accessible name and
   `data-testid`. Do this per screen; it is faster than failed 60 s takes. Read the component source instead when the
   page needs state `probe.ts` cannot reach (a modal opened by a prior action, a drag target).
8. **Write the spec** from `specs/_template.ts` (see "Spec rules"), run `node specs/Vnn-topic.ts` from the workdir.
9. **Verify by looking.** `node support/sheet.mjs out/Vnn.mp4 6` then `Read` the PNG. Check: it ends on the intended
   state, captions match what is on screen, no spinner opening, no error toast, cursor visible. Fix and re-record.
   `ffprobe` duration alone proves nothing. For multi-actor takes, compare BOTH halves **at the same timestamp**: the effect
   on one screen must appear after the click that causes it on the other, never before. Checking each half on its own
   misses a time shift. Also check the terminal/`out/` for `<name>.issues.log` — every console error, uncaught
   exception and HTTP ≥400 response during the take is captured automatically, even ones that never show a visible
   toast; a clean-looking video with a non-empty log is still worth reporting.
10. **Compose** multi-actor takes (`sideBySide([left, right], name)`, which time-aligns them), convert single webm with `toMp4`, then delete
   the `.webm` files so only mp4 remain.
11. **Catalog.** Write `VIDEOS.md`: table `video | file | duration | what it shows | roles | FR covered`, a
    "not recorded" section, and how to re-run. If recording exposed real bugs, report them separately and honestly.
12. **Merge (when asked, or for a reviewer).** Write `manifest.json` (see `scripts/merge.ts` header) and run
    `node support/merge.ts manifest.json`. Result: intro card, a title card per section, all clips on one 1080p canvas.
    Offer compression (`ffmpeg -i in.mp4 -crf 26 out.mp4`) if the file must be sent by chat.

## Spec rules (each one cost a re-recording)

- **Multi-actor sync.** Each actor starts recording seconds apart (it signs in first). Stacking the raw files from 0 makes
  the later actor run AHEAD: the staff screen reacts before the admin clicks. Compose only with `sideBySide` on the paths
  returned by `finish()` in the same run (never a hand-written `hstack`), create **all** scenes before the first story step
  (earlier footage is cut), and finish them together with `Promise.all`. Before the first multi-actor take on a machine or
  after touching `stage.ts`/`compose.ts`, run `node support/sync-test.ts`: it must print `SYNC_OK`.
- **Caption what you observed, never what you expect.** Wait for the real effect (`waitFor`) and then say it. Captions
  written from the spec's intent end up contradicting the screen.
- **Open on a ready screen.** `waitFor` a heading/button before the first caption; a tape starting on a spinner looks broken.
- **Cross-actor effects are late** (polling, websockets). Wait up to the polling interval + margin (`timeout: 25_000`),
  then caption. Do not sleep a fixed time.
- **Fresh login per scene**; never cache storage state (tokens expire in minutes, refresh tokens are single-use).
- **A strict-mode locator hit twice** (caption text equals on-page text): narrow with `getByRole(...).filter(...)`.
- **Clear stale captions** with `say('')` when an actor idles for long, or they mislead.
- **Hold times**: `say` scales the hold with text length. Add extra only for dense screens. Aim ≤ 60 s per video.
- **Headless denies clipboard** (and other permissions): pass `permissions: ['clipboard-write']` and re-take.
- **Confirm dialogs**: find the button by role/name (`getByRole('button', {name: ...})`), not by guessed testid.
- **Reorder / drag actions** may produce no visible change; probe first and choose a move that visibly changes the result.
- **Actions that are valid only in some states** (e.g. an audit lookup after a lock): confirm the precondition in the
  data state, or the scene shows "no data" and has to be cut.
- **Viewport sizes**: desktop 1280×720, phone 390×844 (`PHONE`). Side-by-side scales both to 720 high.
- **Drawing attention without clicking**: `highlight(target, holdMs?)` pulses a red ring around an element (default
  1500 ms) — use it for "look at this number/badge" moments the caption alone would leave the viewer hunting for.
  It does not click, so pair it with `say()` for context; on a dense screen call it before the caption so the ring is
  already visible when the text appears. Every real click (through `click()`, `type()`, or a direct Playwright
  `.click()`) already shows its own expanding red ripple at the click point — no extra call needed to mark "this was
  just clicked".
- Unreadable/ambiguous take → trim the good part (`trim`) and re-record only the tail, then `join2`.

## Output location (chosen once by the user, same layout on macOS and Windows)

`<videos home>` is picked by the user on first run (step 3) and saved in `~/.demo-video/config.json`; the env var
`DEMO_VIDEO_HOME` overrides it. Suggested default: `~/demo-videos` (`C:\Users\<you>\demo-videos` on Windows).

- `<videos home>/<project>/` is the workdir (specs, support, `PLAN.md`, `VIDEOS.md`).
- **Videos always land in `<videos home>/<project>/out/`**: clips `Vnn-topic.mp4` and the merged review video
  (set `output` in `manifest.json` to `out/<Project>-review.mp4`). The path does not depend on the folder you run from.
- Use a short lowercase `<project>` slug (`gala`, `checkout-flow`). Tell the user the full output path at the end.
- Never invent another location; if the user wants a different one, re-run `setup.mjs --home <dir>`.

## Safety

- Credentials: read at call time from a git-ignored file or env; never echo, log, or write them into specs.
- Destructive steps (reset, lock, delete, DB edits) only with the user's explicit OK for that environment, and prefer
  the UI action or an update over `delete-many`. Say what changed in the data when finished.
- Never commit `out/` (videos are large). Do not publish/upload videos anywhere unless asked.

## Deliverable to the user

Report in the user's language: the final path(s), duration, size, which stories were NOT covered and why, and any
bugs/oddities found while recording (with the exact screen and caption timestamp) — cross-check against any
`<name>.issues.log` files in `out/`, not just what was visible on screen. Do not claim full coverage unless the
catalog shows each acceptance criterion mapped to a video.

## Reference

- `references/gotchas.md`: SSO/tenant login, ffmpeg limits, token and data-state traps, a worked example (Gala 2026).
- Worked example (older layout, same approach): `~/demo-videos/gala` (20 clips + merged review video).
