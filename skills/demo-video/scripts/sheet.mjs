// usage: node sheet.mjs <video.mp4> [frames=6] [out.png]  -> 2-column contact sheet; Read the PNG to look at the video.
import { spawnSync } from 'node:child_process';
const [v, n = '6', out = v.replace(/\.mp4$/, '-sheet.png')] = process.argv.slice(2);
const probe = spawnSync('ffprobe', ['-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', v], { encoding: 'utf8' });
const d = parseFloat(probe.stdout);
const frames = Number(n);
const r = spawnSync('ffmpeg', ['-y', '-loglevel', 'error', '-i', v, '-vf', `fps=${frames}/${d},scale=640:-2,tile=2x${Math.ceil(frames / 2)}`, '-frames:v', '1', out], { stdio: 'inherit' });
if (r.status === 0) console.log(`duration=${d.toFixed(1)}s sheet=${out}`);
