# MusePool demo video

Remotion project that renders `docs/media/musepool-demo.mp4` (the README links `MusePool-demo-VO-best-quality.mp4`, the same render with a higher-quality voice-over track): a CSS-3D phone (no WebGL, so it renders the same
in headless Chrome on any Mac) showing mock-ups of the app's screens, with captions and an English voice-over.

| File | Purpose |
|---|---|
| `scripts/make-vo.sh` | Synthesizes the narration with macOS `say` (voice `Samantha`, override with `VO_VOICE`), converts it to AAC in `public/vo/` and writes `src/vo.json` with each line's length. |
| `src/timeline.ts` | Turns `vo.json` into scene start frames: each scene lasts `max(narration + 1 s, minimum)`. |
| `src/Phone.tsx` | The phone: stacked rounded layers for the body, side buttons, Dynamic Island, screen gloss. |
| `src/ui.tsx` | iOS-style primitives used by the mocks (status bar, header, tab bar, rows, sheet, alert, bubbles, toast, touch indicator). |
| `src/screens/*.tsx` | One component per scene; `t` is seconds since the scene started and drives the choreography. |
| `src/scenes.tsx` | Captions, accent colour and phone pose per scene. |
| `src/Demo.tsx` | Composition: background, phone pose springs, crossfades, captions, progress bar, audio. |
| `scripts/encode.mjs` | Encodes the rendered JPEG sequence with the system `ffmpeg` and mixes the narration at the scene offsets (Remotion's bundled ffmpeg needs macOS 15+). |
| `scripts/make-gif.sh` | Silent 960-px GIF preview from the MP4 (ffmpeg, palette-based). |

## Regenerate

```sh
cd video
npm install
npm run vo        # narration (macOS only; needs ffmpeg/ffprobe on PATH)
npm run render    # frames via Remotion, then out/musepool-demo.mp4 via system ffmpeg (1920×1080, 30 fps)
npm run poster    # out/poster.png (convert to JPEG for the README: ffmpeg -i out/poster.png -q:v 3 out/poster.jpg)
npm run gif       # out/musepool-demo.gif
cp out/musepool-demo.mp4 out/musepool-demo.gif ../docs/media/ && cp out/poster.jpg ../docs/media/musepool-demo-poster.jpg
```

`npm run studio` opens the Remotion Studio for scrubbing through the timeline while editing.

The mocks mirror the app's real strings (`MusePool/UI/*.swift`) and the account states/colours from
`MusePoolCore`. Nothing in this folder talks to muse.ai.
