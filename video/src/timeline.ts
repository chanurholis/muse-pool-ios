import vo from './vo.json';

export const FPS = 30;
export const WIDTH = 1920;
export const HEIGHT = 1080;

/** Seconds of silence kept after each narration line. */
const PAD = 1.0;

export type Scene = {id: string; file: string; seconds: number; start: number; frames: number};

export const scenes: Scene[] = (() => {
  let start = 0;
  return vo.scenes.map((s) => {
    const secs = Math.max(s.seconds + PAD, s.min);
    const frames = Math.round(secs * FPS);
    const scene = {id: s.id, file: s.file, seconds: s.seconds, start, frames};
    start += frames;
    return scene;
  });
})();

export const totalFrames = scenes.reduce((a, s) => a + s.frames, 0);
