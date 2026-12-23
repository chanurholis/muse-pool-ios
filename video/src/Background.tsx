import React from 'react';
import {AbsoluteFill} from 'remotion';
import {hexA} from './theme';

export const Background: React.FC<{accent: string; frame: number}> = ({accent, frame}) => (
  <AbsoluteFill style={{background: 'radial-gradient(1400px 900px at 32% 50%, #151b2e 0%, #0b0d14 62%, #07080c 100%)'}}>
    <div
      style={{
        position: 'absolute',
        left: 600 - 620,
        top: 540 - 620 + Math.sin(frame / 90) * 20,
        width: 1240,
        height: 1240,
        borderRadius: '50%',
        background: `radial-gradient(circle, ${hexA(accent, 0.34)} 0%, ${hexA(accent, 0.08)} 35%, rgba(0,0,0,0) 62%)`,
      }}
    />
    <div
      style={{
        position: 'absolute',
        left: 1500 - 500,
        top: 200 - 500,
        width: 1000,
        height: 1000,
        borderRadius: '50%',
        background: `radial-gradient(circle, ${hexA(accent, 0.1)} 0%, rgba(0,0,0,0) 60%)`,
      }}
    />
    <AbsoluteFill
      style={{
        backgroundImage:
          'linear-gradient(rgba(255,255,255,0.04) 1px, transparent 1px), linear-gradient(90deg, rgba(255,255,255,0.04) 1px, transparent 1px)',
        backgroundSize: '96px 96px',
        backgroundPosition: '48px 36px',
        maskImage: 'radial-gradient(1000px 700px at 50% 50%, rgba(0,0,0,1) 0%, rgba(0,0,0,0) 100%)',
        WebkitMaskImage: 'radial-gradient(1000px 700px at 50% 50%, rgba(0,0,0,1) 0%, rgba(0,0,0,0) 100%)',
      }}
    />
    <AbsoluteFill style={{background: 'radial-gradient(1600px 1000px at 50% 50%, rgba(0,0,0,0) 55%, rgba(0,0,0,0.55) 100%)'}} />
  </AbsoluteFill>
);
