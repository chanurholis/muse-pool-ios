import {Easing, interpolate} from 'remotion';
import type {CSSProperties} from 'react';

/** 0..1 progress of t (seconds) between a and b, clamped, eased. */
export const prog = (t: number, a: number, b: number, e: (x: number) => number = Easing.inOut(Easing.cubic)): number =>
  interpolate(t, [a, b], [0, 1], {extrapolateLeft: 'clamp', extrapolateRight: 'clamp', easing: e});

export const out = Easing.out(Easing.cubic);
export const back = Easing.out(Easing.back(1.4));

/** Fade + rise entrance for p in 0..1. */
export const rise = (p: number, px = 14): CSSProperties => ({
  opacity: p,
  transform: `translateY(${(1 - p) * px}px)`,
});

/** Pop entrance (scale + fade). */
export const pop = (p: number): CSSProperties => ({
  opacity: p,
  transform: `scale(${0.92 + 0.08 * p})`,
});

/** 1 while t in [a, b], with fades of `f` seconds at both ends. */
export const window = (t: number, a: number, b: number, f = 0.2): number =>
  Math.min(prog(t, a, a + f, out), 1 - prog(t, b - f, b, out));

/** Characters of `s` revealed between a and b. */
export const typed = (s: string, t: number, a: number, b: number): string =>
  s.slice(0, Math.round(prog(t, a, b, Easing.linear) * s.length));
