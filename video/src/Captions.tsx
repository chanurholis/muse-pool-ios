import React from 'react';
import {interpolate, spring, useVideoConfig} from 'remotion';
import {font, hexA} from './theme';

export const Logo: React.FC<{size: number; style?: React.CSSProperties}> = ({size, style}) => (
  <svg width={size} height={size} viewBox="0 0 64 64" style={style}>
    <defs>
      <linearGradient id="lg" x1="0" y1="0" x2="1" y2="1">
        <stop offset="0" stopColor="#4DA3FF" />
        <stop offset="1" stopColor="#0A5FD6" />
      </linearGradient>
    </defs>
    <circle cx="32" cy="32" r="31" fill="url(#lg)" />
    <circle cx="26" cy="25" r="8" fill="#fff" />
    <path d="M10 48c0-8.5 7.2-14 16-14s16 5.5 16 14z" fill="#fff" />
    <circle cx="43" cy="27" r="6.2" fill="#fff" fillOpacity="0.72" />
    <path d="M41.5 36.5c7.4 0 13.5 4.6 13.5 11.5H44.8c0-4.6-1.9-8.5-5-10.8.7-.4 1.3-.7 1.7-.7z" fill="#fff" fillOpacity="0.72" />
  </svg>
);

export const Brand: React.FC = () => (
  <div style={{position: 'absolute', left: 72, top: 52, display: 'flex', alignItems: 'center', gap: 14, fontFamily: font, color: '#fff'}}>
    <Logo size={44} />
    <span style={{fontSize: 28, fontWeight: 600, letterSpacing: -0.3}}>MusePool</span>
    <span
      style={{
        fontSize: 13,
        fontWeight: 600,
        letterSpacing: 1.2,
        textTransform: 'uppercase',
        color: 'rgba(255,255,255,0.6)',
        border: '1px solid rgba(255,255,255,0.25)',
        borderRadius: 999,
        padding: '4px 10px',
        marginLeft: 4,
      }}
    >
      Demo · mock UI
    </span>
  </div>
);

export const Caption: React.FC<{
  index: number;
  kicker: string;
  title: string;
  body: string;
  chips?: string[];
  accent: string;
  local: number;
  frames: number;
  big?: boolean;
}> = ({index, kicker, title, body, chips, accent, local, frames, big}) => {
  const {fps} = useVideoConfig();
  const enter = (delay: number) =>
    spring({frame: Math.max(0, local - delay), fps, config: {damping: 22, stiffness: 80, mass: 1}});
  const leave = interpolate(local, [frames - 14, frames - 3], [1, 0], {extrapolateLeft: 'clamp', extrapolateRight: 'clamp'});
  const item = (delay: number, dy = 36): React.CSSProperties => {
    const p = enter(delay);
    return {opacity: p * leave, transform: `translateY(${(1 - p) * dy - (1 - leave) * 16}px)`};
  };
  return (
    <div style={{position: 'absolute', left: 1010, top: 0, bottom: 0, width: 840, display: 'flex', flexDirection: 'column', justifyContent: 'center', fontFamily: font, color: '#fff'}}>
      <div style={{display: 'flex', alignItems: 'center', gap: 12, ...item(0, 20)}}>
        <span style={{fontSize: 15, fontWeight: 700, letterSpacing: 2.4, textTransform: 'uppercase', color: accent}}>
          {String(index + 1).padStart(2, '0')}
        </span>
        <span style={{width: 36, height: 2, background: accent, borderRadius: 1}} />
        <span style={{fontSize: 15, fontWeight: 600, letterSpacing: 2.4, textTransform: 'uppercase', color: 'rgba(255,255,255,0.55)'}}>{kicker}</span>
      </div>
      <div style={{fontSize: big ? 112 : 64, fontWeight: 700, letterSpacing: big ? -3 : -1.4, lineHeight: 1.08, marginTop: 22, ...item(3)}}>{title}</div>
      <div style={{fontSize: 30, lineHeight: 1.42, color: 'rgba(255,255,255,0.74)', marginTop: 26, maxWidth: 780, ...item(7)}}>{body}</div>
      {chips && (
        <div style={{display: 'flex', gap: 12, marginTop: 34, flexWrap: 'wrap', ...item(11, 24)}}>
          {chips.map((c) => (
            <span
              key={c}
              style={{
                fontSize: 19,
                fontWeight: 500,
                padding: '10px 18px',
                borderRadius: 999,
                background: hexA(accent, 0.16),
                border: `1px solid ${hexA(accent, 0.45)}`,
                color: '#fff',
              }}
            >
              {c}
            </span>
          ))}
        </div>
      )}
    </div>
  );
};

export const Progress: React.FC<{index: number; total: number; p: number; accent: string}> = ({index, total, p, accent}) => (
  <div style={{position: 'absolute', left: 1010, bottom: 64, display: 'flex', gap: 8}}>
    {Array.from({length: total}).map((_, i) => (
      <div key={i} style={{width: 54, height: 4, borderRadius: 2, background: 'rgba(255,255,255,0.16)', overflow: 'hidden'}}>
        <div style={{width: `${i < index ? 100 : i === index ? p * 100 : 0}%`, height: '100%', background: i <= index ? accent : 'transparent'}} />
      </div>
    ))}
  </div>
);
