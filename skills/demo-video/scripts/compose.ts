import { execFileSync } from 'node:child_process';
import { join } from 'node:path';
import { endedAt, outDir } from './stage.ts';

const ffmpeg = (args: string[]) => execFileSync('ffmpeg', ['-y', '-loglevel', 'error', ...args], { stdio: 'inherit' });
const x264 = ['-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-crf', '20'];
const seconds = (video: string) => Number(execFileSync('ffprobe', ['-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', video]).toString());

/**
 * Put 2+ recordings next to each other, all scaled to `height`, left to right, as an mp4 in outDir.
 * Actors start recording seconds apart (each signs in first), so every head is cut back to the latest start.
 * A video begins at its first painted frame, so the start is measured back from the end:
 * create all scenes before the first story step, or that step is cut off.
 */
export function sideBySide(inputs: string[], name: string, height = 720): string {
    const dest = join(outDir(), `${name}.mp4`);
    const starts = inputs.map((f) => endedAt(f) / 1000 - seconds(f));
    const latest = Math.max(...starts);
    const scaled = inputs.map((_, i) => `[${i}:v]trim=start=${(latest - starts[i]).toFixed(3)},setpts=PTS-STARTPTS,scale=-2:${height}[s${i}]`).join(';');
    const stack = inputs.map((_, i) => `[s${i}]`).join('') + `hstack=inputs=${inputs.length},pad=ceil(iw/2)*2:ceil(ih/2)*2`;
    ffmpeg([...inputs.flatMap((f) => ['-i', f]), '-filter_complex', `${scaled};${stack}`, ...x264, dest]);
    return dest;
}

/** Convert one recording (webm) to mp4. */
export function toMp4(source: string, name: string): string {
    const dest = join(outDir(), `${name}.mp4`);
    ffmpeg(['-i', source, ...x264, dest]);
    return dest;
}

/** Cut `[from, to]` seconds out of a video (re-encoded, frame-accurate). Omit `to` to keep the rest. */
export function trim(source: string, name: string, from: number, to?: number): string {
    const dest = join(outDir(), `${name}.mp4`);
    ffmpeg(['-i', source, '-ss', String(from), ...(to === undefined ? [] : ['-to', String(to)]), ...x264, dest]);
    return dest;
}

/** Join same-size clips back to back (e.g. a trimmed take plus a re-recorded ending). */
export function join2(files: string[], name: string): string {
    const dest = join(outDir(), `${name}.mp4`);
    const chain = files.map((_, i) => `[${i}:v]`).join('') + `concat=n=${files.length}:v=1:a=0[v]`;
    ffmpeg([...files.flatMap((f) => ['-i', f]), '-filter_complex', chain, '-map', '[v]', ...x264, dest]);
    return dest;
}
