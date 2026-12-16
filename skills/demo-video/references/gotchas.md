# Gotchas and patterns

## Tooling facts
- This machine's ffmpeg has `concat` but **no `drawtext`**. Title cards are therefore HTML screenshots (Playwright) →
  `ffmpeg -loop 1 -t N` clips (`merge.ts`). Any language/font works; Vietnamese verified.
- `recordVideo` writes webm at the context's viewport size; set `size` equal to the viewport.
- Run `.ts` directly with Node (≥ 22.6 `--experimental-strip-types`, ≥ 23.6 native). Imports need the `.ts` extension.
  `@playwright/test` is resolved relative to the importing file, so the workdir needs `node_modules` (setup.mjs links a
  parent one or installs it). A symlink target is fine; a missing one gives "Cannot find package '@playwright/test'".
- Cross-platform: scripts are Node only (`setup.mjs`, `sheet.mjs`, `.ts`), no `sh`. Use `path.join`, never hardcode `/`.
  Windows: `node_modules` is linked as a junction (no admin needed); ffmpeg via `winget install Gyan.FFmpeg` (restart the
  shell so PATH updates). The concat list is written with forward slashes on purpose.
- Delete leftovers portably: `node -e "require('fs').readdirSync('out').filter(f=>f.endsWith('.webm')).forEach(f=>require('fs').unlinkSync('out/'+f))"`
  (zsh `rm out/*.webm` errors when nothing matches; macOS `sed -i` needs `-i ''`).
- Background servers: Bash `run_in_background: true`. `nohup … &` may be killed when the turn ends, giving
  `ERR_CONNECTION_REFUSED` on the next turn: check `curl` first and restart.

## Auth patterns
- Plain form: `formLogin({ path, credentials })` from `stage.ts`.
- SSO / OIDC with extra screens: write `login` yourself. Loop until the URL is back on the app, clicking through
  `/select-tenant` (click the tenant text), consent, and DPoP/confirm pages as they appear; then
  `context.storageState({ indexedDB: true })` (token stores often live in IndexedDB) and pass it to the recording context.
- Sign in in a throwaway non-recording context, then record in a fresh context that receives the state, so the login
  screens never appear on tape.
- Role matrix lives in the test-accounts file; a few accounts may be unable to log in: note it, do not fight it.

## Data-state traps
- One-way operations (lock/finalize/close) block replays. Know the way back before recording (UI reset, DB update,
  re-seed) and record destructive stories last.
- Features that depend on prior votes/records need a seed script that is idempotent and unrecorded.
- The UI may legitimately hide an action you wanted to show (e.g. a user cannot score their own item); report that as
  "not recordable through the UI" instead of faking it.
- Optional hints that appear only in specific states (e.g. "resume paused item" only when the queue is empty): read the
  component condition, or reorder the story until the state exists.

## Multi-actor timing
- **Real bug, shipped in 10 videos:** `sideBySide` used to stack inputs from t=0 while the second actor started recording
  ~12 s later (SSO login), so the right screen showed effects seconds before the left screen's click. Slow APIs and caption
  timing were blamed first, wrongly. If cause and effect look reversed, suspect alignment before the product.
- Playwright writes a frame only when the page repaints, and a webm begins at its first frame, not when the page was
  created. `scene()` therefore forces a repaint at start and finish, and `sideBySide` measures each start back from the end
  (`finish time - duration`). `support/sync-test.ts` checks this without a network.
- Files from an earlier run have no recorded end time and `sideBySide` refuses them: re-record, do not guess an offset.
- Delay from polling (e.g. up to 10 s before the other screen updates) is real product behaviour; keep it, caption it.
- Record actors in the same script with `Promise.all([a.say(), b.say()])` for synchronized captions; they run in
  separate contexts, so each has its own video, joined later by `sideBySide`.
- Videos of different lengths are fine for hstack; the shorter one freezes on its last frame.

## Worked example (Gala 2026 karaoke plugin)
Path: `~/demo-videos/gala`. 20 specs (V01–V19 + V11b), seeds (`seed-*.ts`), `PLAN.md`, `VIDEOS.md`,
`Gala-2026-review.mp4` (title card per FR group). It now runs on this skill's helpers (`support/project.ts` holds only the Gala wiring); its SSO
login (`auth` server → tenant select → DPoP confirm) is the model for the SSO pattern above.

## Re-recording after a UI redesign (lessons from Gala)
- Native `<select>` replaced by a custom combobox (`role=combobox` + `[role=listbox] [role=option]`): `selectOption` fails with
  "Element is not a <select>". Click the combobox, then the option by visible text (see `choose()` in the Gala `support/gala.ts`).
  Regex `hasText` with `^` can miss options that start with whitespace or an icon; drop the anchor.
- Checkboxes rendered as `sr-only` inputs under a `<label>`: click the label (`label:has(input[type=checkbox])`), not the input.
- A status line may move out of `role=status`; locate by text (`getByText(...).first()`) when role queries stop matching.
- UI copy can change by state (e.g. a progress line hidden before the show starts): update the wait condition and the caption.
- Prefer in-app navigation (click the sidebar) over `page.goto` between sections; a full reload shows the shell's splash screen on tape.
- One-way steps run by a failing take still happen: a spec that dies after "Lock" leaves the data locked. Probe the new selector on
  the already-locked page first, then unlock once and record.
- Background servers started with `run_in_background` are killed at the `timeout` (default 30 min, max 2 h). For long recording
  sessions start them with `timeout: 7200000` and re-check ports before each batch.
- Local run config kept in git stashes (`git stash apply <sha>`, never pop): re-apply after switching branches; resolve conflicts
  by keeping upstream blocks the stash did not touch.
