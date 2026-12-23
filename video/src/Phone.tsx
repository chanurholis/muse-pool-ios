import React from 'react';
import {SCREEN_W, SCREEN_H} from './ui';

const BEZEL = 15;
const R = 64;
export const FRAME_W = SCREEN_W + BEZEL * 2;
export const FRAME_H = SCREEN_H + BEZEL * 2;
const LAYERS = 15;
const STEP = 3.1;
const DEPTH = LAYERS * STEP;

const SideButton: React.FC<{side: 'left' | 'right'; top: number; height: number}> = ({side, top, height}) => (
  <div
    style={{
      position: 'absolute',
      top,
      height,
      width: 5,
      [side]: -4,
      borderRadius: 3,
      background: 'linear-gradient(90deg, #4a4a50, #8d8d94 50%, #4a4a50)',
      transform: `translateZ(${-DEPTH * 0.28}px)`,
      boxShadow: '0 0 0 1px rgba(0,0,0,0.3)',
    }}
  />
);

/**
 * A generic modern iPhone built from stacked CSS layers, so it renders deterministically in headless Chrome
 * without WebGL. `ry`/`rx` are degrees; the screen content is the children (393×852 CSS px).
 */
export const Phone: React.FC<{
  ry: number;
  rx: number;
  rz?: number;
  x: number;
  y: number;
  scale: number;
  opacity?: number;
  children: React.ReactNode;
}> = ({ry, rx, rz = 0, x, y, scale, opacity = 1, children}) => {
  const rad = (ry * Math.PI) / 180;
  const gloss = 0.07 + 0.09 * Math.max(0, Math.sin(rad + 0.6));
  const shadowShift = Math.sin(rad) * 60;
  return (
    <div
      style={{
        position: 'absolute',
        left: x - FRAME_W / 2,
        top: y - FRAME_H / 2,
        width: FRAME_W,
        height: FRAME_H,
        perspective: 2600,
        perspectiveOrigin: '50% 45%',
        opacity,
      }}
    >
      <div
        style={{
          position: 'absolute',
          left: '6%',
          right: '6%',
          bottom: -40 - rx * 2,
          height: 110,
          borderRadius: '50%',
          background: 'rgba(0,0,0,0.6)',
          filter: 'blur(42px)',
          transform: `translateX(${shadowShift}px) scale(${scale * (0.9 - Math.abs(Math.sin(rad)) * 0.25)}, ${scale})`,
        }}
      />
      <div
        style={{
          position: 'absolute',
          inset: 0,
          transformStyle: 'preserve-3d',
          transform: `scale(${scale}) rotateX(${rx}deg) rotateY(${ry}deg) rotateZ(${rz}deg)`,
        }}
      >
        {Array.from({length: LAYERS}).map((_, i) => {
          const z = -(i + 1) * STEP;
          const isBack = i === LAYERS - 1;
          return (
            <div
              key={i}
              style={{
                position: 'absolute',
                inset: 0,
                borderRadius: R,
                transform: `translateZ(${z}px)`,
                background: isBack
                  ? 'linear-gradient(155deg, #4a4a50 0%, #202024 55%, #141417 100%)'
                  : i < 2 || i > LAYERS - 4
                    ? 'linear-gradient(90deg, #3c3c42, #74747c 50%, #3c3c42)'
                    : 'linear-gradient(90deg, #5a5a61, #a6a6ae 50%, #5a5a61)',
                boxShadow: isBack ? 'inset 0 0 0 1px rgba(255,255,255,0.06)' : 'inset 0 0 0 1px rgba(0,0,0,0.25)',
              }}
            >
              {isBack && (
                <div
                  style={{
                    position: 'absolute',
                    left: 24,
                    top: 24,
                    width: 150,
                    height: 150,
                    borderRadius: 40,
                    background: 'linear-gradient(150deg, #2d2d32, #16161a)',
                    boxShadow: 'inset 0 0 0 1px rgba(255,255,255,0.08)',
                  }}
                >
                  {[
                    [22, 22],
                    [86, 22],
                    [22, 86],
                  ].map(([l, t], k) => (
                    <div
                      key={k}
                      style={{
                        position: 'absolute',
                        left: l,
                        top: t,
                        width: 42,
                        height: 42,
                        borderRadius: '50%',
                        background: 'radial-gradient(circle at 40% 35%, #3a3f55 0%, #0c0d14 60%)',
                        boxShadow: 'inset 0 0 0 4px #26262b, 0 0 0 1px rgba(255,255,255,0.08)',
                      }}
                    />
                  ))}
                </div>
              )}
            </div>
          );
        })}
        <SideButton side="left" top={175} height={34} />
        <SideButton side="left" top={236} height={70} />
        <SideButton side="left" top={318} height={70} />
        <SideButton side="right" top={240} height={112} />
        <div
          style={{
            position: 'absolute',
            inset: 0,
            borderRadius: R,
            background: '#060608',
            transform: 'translateZ(0.6px)',
            boxShadow: 'inset 0 0 0 2px #303036, inset 0 0 0 3px #0a0a0c',
          }}
        >
          <div
            style={{
              position: 'absolute',
              left: BEZEL,
              top: BEZEL,
              width: SCREEN_W,
              height: SCREEN_H,
              borderRadius: R - BEZEL,
              overflow: 'hidden',
              background: '#000',
            }}
          >
            {children}
            <div
              style={{
                position: 'absolute',
                top: 11,
                left: '50%',
                transform: 'translateX(-50%)',
                width: 124,
                height: 36,
                borderRadius: 20,
                background: '#000',
              }}
            />
            <div
              style={{
                position: 'absolute',
                inset: 0,
                pointerEvents: 'none',
                background: `linear-gradient(${110 + ry * 0.8}deg, rgba(255,255,255,${gloss}) 0%, rgba(255,255,255,0) 42%, rgba(255,255,255,0) 100%)`,
              }}
            />
          </div>
        </div>
      </div>
    </div>
  );
};
