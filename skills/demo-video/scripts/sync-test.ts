// Self-check, no network or login: two actors start recording 6 s apart and flash red at the same instant.
// In the composed video both halves must turn red together.   node support/sync-test.ts
import { execFileSync } from 'node:child_process';
import { rmSync } from 'node:fs';
import { sideBySide } from './compose.ts';
import { launch, scene, type Scene } from './stage.ts';

const size = { width: 640, height: 360 };
const FPS = 25;
const browser = await launch();
let video = '';
const raw: string[] = [];
try {
    // One page keeps animating and one stays still: the two ways Playwright times a recording.
    const actor = async (name: string, motion: string) => {
        const s = await scene(browser, { name, size });
        await s.page.setContent(`<body style="margin:0;background:#fff"><style>@keyframes k{to{width:60px}}</style><div style="height:8px;background:#000;${motion}"></div>`);
        return s;
    };
    const a: Scene = await actor('sync-a', '');
    await a.pause(6000);
    const b = await actor('sync-b', 'animation:k 1s linear infinite');
    await b.pause(2000);
    await Promise.all([a, b].map((s) => s.page.evaluate(() => void (document.body.style.background = '#f00'))));
    await b.pause(2000);
    raw.push(...(await Promise.all([a.finish(), b.finish()])));
    video = sideBySide(raw, 'sync-test', size.height);
} finally {
    await browser.close();
}

const redAt = (half: 0 | 1) => {
    const rgb = execFileSync('ffmpeg', ['-loglevel', 'error', '-i', video, '-vf', `crop=iw/2:ih:${half}*iw/2:0,fps=${FPS},scale=1:1`, '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-'], { maxBuffer: 1 << 26 });
    for (let i = 0; i < rgb.length; i += 3) if (rgb[i] > 180 && rgb[i + 1] < 90) return i / 3 / FPS;
    throw new Error(`half ${half} never turned red`);
};
const [left, right] = [redAt(0), redAt(1)];
for (const f of [video, ...raw]) rmSync(f, { force: true });
const gap = Math.abs(left - right);
console.log(`left red at ${left.toFixed(2)}s, right red at ${right.toFixed(2)}s, gap ${gap.toFixed(2)}s`);
// Both flashed 2 s after the second actor appeared; red from frame 0 would mean the story was cut off.
if (gap > 0.5 || left < 1 || left > 3.5) { console.error('SYNC_FAIL: the two screens are not time-aligned. Do not record.'); process.exit(1); }
console.log('SYNC_OK');
