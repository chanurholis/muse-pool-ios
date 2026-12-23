import React from 'react';
import {AbsoluteFill, Audio, Sequence, getInputProps, interpolate, interpolateColors, spring, staticFile, useCurrentFrame, useVideoConfig} from 'remotion';
import {scenes, FPS} from './timeline';
import {Phone} from './Phone';
import {Background} from './Background';
import {Brand, Caption, Progress} from './Captions';
import {sceneMeta, Pose} from './scenes';

const lerpPose = (a: Pose, b: Pose, t: number): Pose => ({
  ry: a.ry + (b.ry - a.ry) * t,
  rx: a.rx + (b.rx - a.rx) * t,
  rz: a.rz + (b.rz - a.rz) * t,
});

export const Demo: React.FC = () => {
  const frame = useCurrentFrame();
  // `--props='{"audio":false}'` renders frames only; scripts/encode.mjs mixes the narration afterwards.
  const withAudio = (getInputProps() as {audio?: boolean}).audio !== false;
  const {fps} = useVideoConfig();

  let idx = scenes.findIndex((s) => frame >= s.start && frame < s.start + s.frames);
  if (idx < 0) idx = scenes.length - 1;
  const scene = scenes[idx];
  const local = Math.min(frame - scene.start, scene.frames - 1);
  const meta = sceneMeta[idx];
  const t = local / FPS;

  // Phone pose: springs from one scene's pose to the next, starting a few frames early.
  let pose = {...sceneMeta[0].pose};
  for (let i = 1; i < scenes.length; i++) {
    const f = frame - (scenes[i].start - 8);
    if (f < 0) break;
    const p = spring({frame: f, fps, config: {damping: 15, stiffness: 55, mass: 1.15}});
    pose = lerpPose(pose, sceneMeta[i].pose, p);
  }

  const enter = spring({frame, fps, config: {damping: 19, stiffness: 42, mass: 1.4}});
  const entryRy = interpolate(enter, [0, 1], [-85, 0]);
  const entryScale = interpolate(enter, [0, 1], [0.66, 1]);
  const entryY = interpolate(enter, [0, 1], [220, 0]);
  const entryOpacity = interpolate(frame, [0, 16], [0, 1], {extrapolateRight: 'clamp'});

  const isLast = idx === scenes.length - 1;
  const outroRy = isLast ? interpolate(local, [0, scene.frames], [0, 48]) : 0;

  const ry = pose.ry + entryRy + outroRy + 3.2 * Math.sin(frame / 41);
  const rx = pose.rx + 1.4 * Math.sin(frame / 57);
  const rz = pose.rz + 0.4 * Math.sin(frame / 71);
  const y = 556 + entryY + 7 * Math.sin(frame / 37);

  // Accent colour eases across scene boundaries.
  const prevAccent = idx > 0 ? sceneMeta[idx - 1].accent : meta.accent;
  const accent = interpolateColors(local, [0, 14], [prevAccent, meta.accent]);

  // Crossfade the previous screen into the new one.
  const fade = interpolate(local, [0, 12], [0, 1], {extrapolateRight: 'clamp'});
  const prevScreen = idx > 0 && local < 12 ? sceneMeta[idx - 1].render((scenes[idx - 1].frames - 1) / FPS) : null;

  return (
    <AbsoluteFill style={{background: '#07080c'}}>
      <Background accent={accent} frame={frame} />
      <Brand />
      <Phone ry={ry} rx={rx} rz={rz} x={600} y={y} scale={entryScale} opacity={entryOpacity}>
        {prevScreen}
        <div style={{position: 'absolute', inset: 0, opacity: fade}}>{meta.render(t)}</div>
      </Phone>
      <Caption
        index={idx}
        kicker={meta.kicker}
        title={meta.title}
        body={meta.body}
        chips={meta.chips}
        accent={meta.accent}
        local={local}
        frames={scene.frames}
        big={meta.big}
      />
      <Progress index={idx} total={scenes.length} p={local / scene.frames} accent={meta.accent} />
      {withAudio &&
        scenes.map((s) => (
        <Sequence key={s.id} from={s.start + 6} durationInFrames={s.frames - 6} layout="none">
          <Audio src={staticFile(s.file)} />
        </Sequence>
        ))}
    </AbsoluteFill>
  );
};
