// Encodes the image sequence rendered by `remotion render --sequence` into an MP4 with the system ffmpeg,
// mixing the narration clips at the offsets the composition uses. Remotion's own bundled ffmpeg needs
// macOS 15+, which the development Mac does not have; this path works on any machine with ffmpeg on PATH.
import {readFileSync, readdirSync} from 'node:fs';
import {spawnSync} from 'node:child_process';
import {resolve, dirname} from 'node:path';
import {fileURLToPath} from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const FPS = 30;
const PAD = 1.0; // keep in step with src/timeline.ts
const AUDIO_LEAD = 6; // frames; keep in step with src/Demo.tsx

const vo = JSON.parse(readFileSync(resolve(root, 'src/vo.json'), 'utf8'));
let start = 0;
const clips = vo.scenes.map((s) => {
  const frames = Math.round(Math.max(s.seconds + PAD, s.min) * FPS);
  const clip = {file: resolve(root, 'public', s.file), delayMs: Math.round(((start + AUDIO_LEAD) / FPS) * 1000)};
  start += frames;
  return clip;
});

const framesDir = resolve(root, 'out/frames');
const first = readdirSync(framesDir).filter((f) => f.endsWith('.jpeg')).sort()[0];
if (!first) throw new Error('no frames in out/frames; run `npm run frames` first');
const m = first.match(/^(.*?)(\d+)\.jpeg$/);
const pattern = resolve(framesDir, `${m[1]}%0${m[2].length}d.jpeg`);
const out = resolve(root, process.argv[2] ?? 'out/musepool-demo.mp4');

const args = ['-nostdin', '-y', '-framerate', String(FPS), '-start_number', String(parseInt(m[2], 10)), '-i', pattern];
for (const c of clips) args.push('-i', c.file);
const delayed = clips.map((c, i) => `[${i + 1}:a]adelay=${c.delayMs}|${c.delayMs}[a${i}]`).join(';');
// apad + -shortest: the audio track is padded with silence to the video's full length.
const mix = clips.map((_, i) => `[a${i}]`).join('') + `amix=inputs=${clips.length}:normalize=0,apad[mix]`;
args.push(
  '-filter_complex', `${delayed};${mix}`,
  '-map', '0:v', '-map', '[mix]',
  '-c:v', 'libx264', '-preset', 'medium', '-crf', '20', '-pix_fmt', 'yuv420p', '-movflags', '+faststart',
  '-c:a', 'aac', '-b:a', '160k', '-ar', '48000',
  '-shortest', out,
);
console.log('ffmpeg', args.join(' '));
const r = spawnSync('ffmpeg', args, {stdio: 'inherit'});
process.exit(r.status ?? 1);
