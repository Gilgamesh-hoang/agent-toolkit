// usage: node setup.mjs <project> [--home <dir>] [--node-modules <dir>]
//        node setup.mjs --show-home
// Workdir = <videos home>/<project>; an absolute <project> is used as-is. Videos always end up in <workdir>/out.
// The videos home is chosen by the USER once and remembered in ~/.demo-video/config.json.
// Resolution: --home (saved) > env DEMO_VIDEO_HOME > saved config > not set (exit 2: ask the user, never guess).
// Works on macOS and Windows (no shell scripts).
import { copyFileSync, existsSync, mkdirSync, readFileSync, symlinkSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { homedir } from 'node:os';
import { dirname, isAbsolute, join, resolve } from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const skill = join(dirname(fileURLToPath(import.meta.url)), '..');
const args = process.argv.slice(2);
const take = (flag) => { const i = args.indexOf(flag); return i >= 0 ? args.splice(i, 2)[1] : undefined; };
const nmArg = take('--node-modules');
const homeArg = take('--home');
const showHome = args.includes('--show-home');
const project = args.find((a) => !a.startsWith('--'));

const configFile = join(homedir(), '.demo-video', 'config.json');
const expand = (p) => resolve(p.replace(/^~(?=$|[\\/])/, homedir()));
const saved = existsSync(configFile) ? JSON.parse(readFileSync(configFile, 'utf8')).videosHome : undefined;
if (homeArg) {
  mkdirSync(dirname(configFile), { recursive: true });
  writeFileSync(configFile, JSON.stringify({ videosHome: expand(homeArg) }, null, 2));
}
const home = homeArg ? expand(homeArg) : process.env.DEMO_VIDEO_HOME ? expand(process.env.DEMO_VIDEO_HOME) : saved;

if (showHome) { console.log(home ?? 'NOT_SET'); process.exit(home ? 0 : 2); }
if (!project) { console.error('usage: node setup.mjs <project> [--home <dir>] [--node-modules <dir>]'); process.exit(1); }
if (!home && !isAbsolute(project)) {
  console.error(`FIRST_RUN: the videos folder is not chosen yet. STOP and ask the user where to save videos (suggest ${join(homedir(), 'demo-videos')}), then re-run with --home <dir>.`);
  process.exit(2);
}
const dir = isAbsolute(project) ? project : join(home, project);
for (const d of ['support', 'specs', 'out']) mkdirSync(join(dir, d), { recursive: true });

const put = (from, to) => existsSync(to) || copyFileSync(from, to);
for (const f of ['stage.ts', 'compose.ts', 'merge.ts', 'sheet.mjs', 'sync-test.ts', 'probe.ts']) put(join(skill, 'scripts', f), join(dir, 'support', f));
put(join(skill, 'templates/project.ts'), join(dir, 'support/project.ts'));
put(join(skill, 'templates/spec.ts'), join(dir, 'specs/_template.ts'));
if (!existsSync(join(dir, '.gitignore'))) writeFileSync(join(dir, '.gitignore'), 'out/\nnode_modules\n');

const nm = join(dir, 'node_modules');
if (!existsSync(join(nm, '@playwright/test'))) {
  let found = nmArg;
  if (!found) {
    try { found = dirname(dirname(dirname(createRequire(join(process.cwd(), 'x.js')).resolve('@playwright/test/package.json')))); } catch {}
  }
  if (found) {
    symlinkSync(found, nm, 'junction'); // junction needs no admin rights on Windows; plain dir link on macOS
    console.log(`node_modules -> ${found}`);
  } else {
    const run = (c) => spawnSync(c, { cwd: dir, shell: true, stdio: 'inherit' });
    // `npm init -y` writes "type": "commonjs", which breaks every import/export in support/*.ts and specs/*.ts.
    run('npm init -y'); run('npm pkg set type=module'); run('npm i -D @playwright/test');
  }
}
spawnSync('npx playwright install chromium', { cwd: dir, shell: true, stdio: 'inherit' });

if (spawnSync('ffmpeg', ['-version']).error) console.log('WARN: ffmpeg not on PATH (macOS: brew install ffmpeg, Windows: winget install Gyan.FFmpeg)');
const [maj, min] = process.versions.node.split('.').map(Number);
if (maj < 22 || (maj === 22 && min < 6)) console.log(`WARN: Node ${process.version} cannot run .ts; use >= 22.6 (with --experimental-strip-types) or >= 23.6`);
console.log(`\nready: ${dir}\nvideos: ${join(dir, 'out')}\nnext: edit support/project.ts, then: cd "${dir}" && node specs/<spec>.ts`);
