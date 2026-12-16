/**
 * Merge finished mp4s into one review video with a title card before each section.
 * Cards are HTML screenshots (any language, any font); ffmpeg here has no drawtext.
 *
 *   node support/merge.ts manifest.json
 *
 * manifest.json:
 *   { "title": "...", "subtitle": "...", "output": "Review.mp4", "clipsDir": "out",
 *     "width": 1920, "height": 1080, "fps": 30, "introSecs": 4, "cardSecs": 2.5,
 *     "sections": [ { "code": "V01", "title": "...", "meta": ["FR-10", "Admin + staff"], "clips": ["V01-x.mp4"] } ] }
 */
import { chromium } from '@playwright/test';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, readFileSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, isAbsolute, join, resolve } from 'node:path';

interface Section { code: string; title: string; meta?: string[]; clips: string[] }
interface Manifest {
    title: string; subtitle?: string; output: string; clipsDir?: string;
    width?: number; height?: number; fps?: number; introSecs?: number; cardSecs?: number; sections: Section[];
}

const manifestPath = resolve(process.argv[2] ?? 'manifest.json');
const m: Manifest = JSON.parse(readFileSync(manifestPath, 'utf8'));
const base = dirname(manifestPath);
const W = m.width ?? 1920, H = m.height ?? 1080, FPS = m.fps ?? 30;
const abs = (p: string) => (isAbsolute(p) ? p : join(base, p));
const tmp = mkdtempSync(join(tmpdir(), 'demo-merge-'));
const esc = (s: string) => s.replace(/[&<>]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;' })[c]!);
const ff = (a: string[]) => execFileSync('ffmpeg', ['-y', '-loglevel', 'error', ...a], { stdio: 'inherit' });

const html = (body: string) => `<body style="margin:0;width:${W}px;height:${H}px;background:#11141c;color:#fff;font-family:system-ui,Arial,sans-serif;display:flex;flex-direction:column;align-items:center;justify-content:center;text-align:center;gap:18px">${body}</body>`;

const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: W, height: H } });
const cardClip = async (name: string, body: string, secs: number) => {
    await page.setContent(html(body));
    const png = join(tmp, `${name}.png`), mp4 = join(tmp, `${name}.mp4`);
    await page.screenshot({ path: png });
    ff(['-loop', '1', '-t', String(secs), '-i', png, '-vf', `fps=${FPS},format=yuv420p`, '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '20', mp4]);
    return mp4;
};

const parts: string[] = [];
const total = m.sections.length;
parts.push(await cardClip('intro',
    `<div style="font:700 72px system-ui">${esc(m.title)}</div>` +
    (m.subtitle ? `<div style="font:36px system-ui;color:#aab4c8">${esc(m.subtitle)}</div>` : ''), m.introSecs ?? 4));

for (const [i, s] of m.sections.entries()) {
    parts.push(await cardClip(`card-${i}`,
        `<div style="font:700 36px system-ui;color:#ff5a5a">${i + 1}/${total} · ${esc(s.code)}</div>` +
        `<div style="font:700 68px system-ui">${esc(s.title)}</div>` +
        (s.meta ?? []).map((t, k) => `<div style="font:${k ? 34 : 40}px system-ui;color:${k ? '#aab4c8' : '#8cc8ff'}">${esc(t)}</div>`).join(''),
        m.cardSecs ?? 2.5));
    for (const [j, c] of s.clips.entries()) {
        const out = join(tmp, `clip-${i}-${j}.mp4`);
        ff(['-i', abs(join(m.clipsDir ?? '.', c)), '-vf',
            `scale=${W}:${H}:force_original_aspect_ratio=decrease,pad=${W}:${H}:(ow-iw)/2:(oh-ih)/2:color=0x11141c,fps=${FPS},format=yuv420p`,
            '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '20', '-an', out]);
        parts.push(out);
    }
    console.log('done', s.code);
}
await browser.close();

const list = join(tmp, 'list.txt');
writeFileSync(list, parts.map((p) => `file '${p.replaceAll('\\', '/')}'`).join('\n'));
const final = abs(m.output);
ff(['-f', 'concat', '-safe', '0', '-i', list, '-c', 'copy', '-movflags', '+faststart', final]);
console.log('OK', final);
