import React from 'react';
import {Acc, State, blend, font, hexA, palette, stateInfo} from './theme';
import {prog, out, back} from './anim';

export const SCREEN_W = 393;
export const SCREEN_H = 852;

export const Screen: React.FC<{bg?: string; children: React.ReactNode}> = ({bg = '#F2F2F7', children}) => (
  <div
    style={{
      position: 'absolute',
      inset: 0,
      background: bg,
      fontFamily: font,
      color: '#000',
      display: 'flex',
      flexDirection: 'column',
      overflow: 'hidden',
    }}
  >
    {children}
  </div>
);

export const StatusBar: React.FC<{light?: boolean}> = ({light}) => {
  const c = light ? '#fff' : '#000';
  return (
    <div
      style={{
        height: 54,
        flex: 'none',
        display: 'flex',
        alignItems: 'flex-end',
        justifyContent: 'space-between',
        padding: '0 28px 8px 36px',
        fontSize: 17,
        fontWeight: 600,
        color: c,
      }}
    >
      <span>9:41</span>
      <div style={{display: 'flex', gap: 7, alignItems: 'center'}}>
        <svg width="19" height="12" viewBox="0 0 19 12">
          {[0, 1, 2, 3].map((i) => (
            <rect key={i} x={i * 5} y={9 - i * 3} width="3.4" height={3 + i * 3} rx="1" fill={c} />
          ))}
        </svg>
        <svg width="17" height="12" viewBox="0 0 17 12">
          <path d="M8.5 11.2 L10.6 9 A3 3 0 0 0 6.4 9 Z" fill={c} />
          <path d="M3.6 6.2 A7 7 0 0 1 13.4 6.2" stroke={c} strokeWidth="2" fill="none" />
          <path d="M0.9 3.3 A11 11 0 0 1 16.1 3.3" stroke={c} strokeWidth="2" fill="none" />
        </svg>
        <svg width="28" height="13" viewBox="0 0 28 13">
          <rect x="0.5" y="0.5" width="24" height="12" rx="3.5" stroke={c} strokeOpacity="0.4" fill="none" />
          <rect x="2" y="2" width="20" height="9" rx="2" fill={c} />
          <rect x="25.5" y="4.5" width="1.8" height="4" rx="0.9" fill={c} fillOpacity="0.5" />
        </svg>
      </div>
    </div>
  );
};

export const Avatar: React.FC<{acc: Acc; size?: number; status?: boolean; dim?: boolean}> = ({
  acc,
  size = 36,
  status = true,
  dim,
}) => (
  <div style={{position: 'relative', width: size, height: size, flex: 'none', opacity: dim ? 0.45 : 1}}>
    <div
      style={{
        width: size,
        height: size,
        borderRadius: '50%',
        background: palette[acc.color],
        color: '#fff',
        fontWeight: 700,
        fontSize: size * 0.42,
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'center',
        letterSpacing: -0.5,
      }}
    >
      {acc.initials}
    </div>
    {status && (
      <div
        style={{
          position: 'absolute',
          right: -1,
          bottom: -1,
          width: size * 0.3,
          height: size * 0.3,
          borderRadius: '50%',
          background: stateInfo[acc.state].color,
          boxShadow: '0 0 0 2px #fff',
        }}
      />
    )}
  </div>
);

export const Badge: React.FC<{state: State; detail?: string; size?: number}> = ({state, detail, size = 12}) => (
  <div style={{display: 'flex', alignItems: 'center', gap: 4, fontSize: size, color: stateInfo[state].color, fontWeight: 500}}>
    <div style={{width: size * 0.6, height: size * 0.6, borderRadius: '50%', background: stateInfo[state].color}} />
    <span>{detail ?? stateInfo[state].label}</span>
  </div>
);

export const Dots: React.FC<{total: number; index: number}> = ({total, index}) => (
  <div style={{display: 'flex', gap: 4, marginRight: 4}}>
    {Array.from({length: total}).map((_, i) => (
      <div
        key={i}
        style={{width: 6, height: 6, borderRadius: '50%', background: i === index ? '#000' : 'rgba(60,60,67,0.3)'}}
      />
    ))}
  </div>
);

const Chevrons: React.FC = () => (
  <svg width="16" height="22" viewBox="0 0 16 22" style={{margin: '0 6px'}}>
    <path d="M3 8 L8 3 L13 8" stroke="#000" strokeWidth="2.4" fill="none" strokeLinecap="round" strokeLinejoin="round" />
    <path d="M3 14 L8 19 L13 14" stroke="#000" strokeWidth="2.4" fill="none" strokeLinecap="round" strokeLinejoin="round" />
  </svg>
);

/** The always-visible account header (FR-20/21). */
export const Header: React.FC<{acc: Acc; index: number; total?: number; detail?: string}> = ({acc, index, total = 4, detail}) => (
  <div
    style={{
      flex: 'none',
      display: 'flex',
      alignItems: 'center',
      gap: 12,
      padding: '8px 16px',
      background: blend(palette[acc.color], 0.16),
      borderBottom: '1px solid rgba(60,60,67,0.2)',
    }}
  >
    <Avatar acc={acc} size={38} />
    <div style={{display: 'flex', flexDirection: 'column', gap: 2, flex: 1, minWidth: 0}}>
      <div style={{fontSize: 17, fontWeight: 600, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis'}}>
        {acc.label}
      </div>
      <Badge state={acc.state} detail={detail} />
    </div>
    <Dots total={total} index={index} />
    <Chevrons />
  </div>
);

export const NavBar: React.FC<{title: string; left?: string; right?: string; large?: boolean}> = ({title, left, right, large}) => (
  <div style={{flex: 'none', padding: large ? '10px 16px 6px' : '12px 16px', position: 'relative'}}>
    {!large && (
      <div style={{display: 'flex', alignItems: 'center', justifyContent: 'space-between', fontSize: 17}}>
        <span style={{color: '#0A84FF', minWidth: 60}}>{left ?? ''}</span>
        <span style={{fontWeight: 600}}>{title}</span>
        <span style={{color: '#0A84FF', minWidth: 60, textAlign: 'right'}}>{right ?? ''}</span>
      </div>
    )}
    {large && (
      <div style={{display: 'flex', alignItems: 'flex-end', justifyContent: 'space-between'}}>
        <span style={{fontSize: 34, fontWeight: 700, letterSpacing: -0.5}}>{title}</span>
        {right && <span style={{color: '#0A84FF', fontSize: 17, paddingBottom: 6}}>{right}</span>}
      </div>
    )}
  </div>
);

const ChatIcon = (c: string) => (
  <svg width="26" height="26" viewBox="0 0 24 24">
    <path d="M4 3.5h16a2.5 2.5 0 0 1 2.5 2.5v8.5a2.5 2.5 0 0 1-2.5 2.5H10l-5.2 4v-4H4A2.5 2.5 0 0 1 1.5 14.5V6A2.5 2.5 0 0 1 4 3.5z" fill={c} />
  </svg>
);
const PeopleIcon = (c: string) => (
  <svg width="28" height="26" viewBox="0 0 28 24">
    <circle cx="10" cy="7.5" r="4.2" fill={c} />
    <path d="M2 21c0-4.4 3.6-7.5 8-7.5s8 3.1 8 7.5z" fill={c} />
    <circle cx="19.5" cy="8.5" r="3.3" fill={c} fillOpacity="0.75" />
    <path d="M18.6 13.2c3.9 0 7.4 2.6 7.4 7.8h-5.8c0-3.1-1.1-5.6-3.1-7.3.5-.3 1-.5 1.5-.5z" fill={c} fillOpacity="0.75" />
  </svg>
);
const GearIcon = (c: string) => (
  <svg width="26" height="26" viewBox="0 0 24 24">
    <circle cx="12" cy="12" r="7.2" stroke={c} strokeWidth="3.4" strokeDasharray="3.1 2.55" fill="none" />
    <circle cx="12" cy="12" r="4.6" fill={c} />
    <circle cx="12" cy="12" r="2" fill="#F9F9F9" />
  </svg>
);

export const TabBar: React.FC<{active: 'chat' | 'accounts' | 'settings'}> = ({active}) => {
  const tabs = [
    {id: 'chat', label: 'Chat', icon: ChatIcon},
    {id: 'accounts', label: 'Accounts', icon: PeopleIcon},
    {id: 'settings', label: 'Settings', icon: GearIcon},
  ] as const;
  return (
    <div
      style={{
        flex: 'none',
        height: 83,
        background: 'rgba(249,249,249,0.96)',
        borderTop: '1px solid rgba(60,60,67,0.2)',
        display: 'flex',
        justifyContent: 'space-around',
        alignItems: 'flex-start',
        paddingTop: 6,
        position: 'relative',
      }}
    >
      {tabs.map((t) => {
        const c = t.id === active ? '#0A84FF' : '#8E8E93';
        return (
          <div key={t.id} style={{display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 2, width: 90}}>
            {t.icon(c)}
            <span style={{fontSize: 10, fontWeight: 500, color: c}}>{t.label}</span>
          </div>
        );
      })}
      <HomeIndicator />
    </div>
  );
};

export const HomeIndicator: React.FC<{light?: boolean}> = ({light}) => (
  <div
    style={{
      position: 'absolute',
      bottom: 8,
      left: '50%',
      transform: 'translateX(-50%)',
      width: 134,
      height: 5,
      borderRadius: 3,
      background: light ? 'rgba(255,255,255,0.9)' : '#000',
    }}
  />
);

export const Group: React.FC<{header?: string; footer?: string; children: React.ReactNode; style?: React.CSSProperties}> = ({
  header,
  footer,
  children,
  style,
}) => (
  <div style={{padding: '0 16px', ...style}}>
    {header && (
      <div style={{fontSize: 13, color: '#6E6E73', textTransform: 'uppercase', padding: '14px 16px 6px', letterSpacing: 0.2}}>
        {header}
      </div>
    )}
    <div style={{background: '#fff', borderRadius: 10, overflow: 'hidden'}}>{children}</div>
    {footer && <div style={{fontSize: 13, color: '#6E6E73', padding: '8px 16px 0', lineHeight: 1.3}}>{footer}</div>}
  </div>
);

export const Row: React.FC<{
  children: React.ReactNode;
  last?: boolean;
  inset?: number;
  style?: React.CSSProperties;
  height?: number;
}> = ({children, last, inset = 16, style, height}) => (
  <div style={{position: 'relative'}}>
    <div style={{display: 'flex', alignItems: 'center', gap: 12, padding: '11px 16px', minHeight: height ?? 44, ...style}}>
      {children}
    </div>
    {!last && <div style={{position: 'absolute', left: inset, right: 0, bottom: 0, height: 1, background: 'rgba(60,60,67,0.18)'}} />}
  </div>
);

export const Chevron: React.FC = () => (
  <svg width="8" height="14" viewBox="0 0 8 14">
    <path d="M1 1 L7 7 L1 13" stroke="#C7C7CC" strokeWidth="2" fill="none" strokeLinecap="round" strokeLinejoin="round" />
  </svg>
);

export const Toggle: React.FC<{on: boolean}> = ({on}) => (
  <div style={{width: 51, height: 31, borderRadius: 16, background: on ? '#34C759' : '#E9E9EA', position: 'relative', flex: 'none'}}>
    <div
      style={{
        position: 'absolute',
        top: 2,
        left: on ? 22 : 2,
        width: 27,
        height: 27,
        borderRadius: '50%',
        background: '#fff',
        boxShadow: '0 3px 8px rgba(0,0,0,0.15), 0 1px 1px rgba(0,0,0,0.16)',
      }}
    />
  </div>
);

export const Button: React.FC<{label: string; kind?: 'filled' | 'tinted' | 'plain'; color?: string; style?: React.CSSProperties}> = ({
  label,
  kind = 'filled',
  color = '#0A84FF',
  style,
}) => (
  <div
    style={{
      padding: '14px 18px',
      borderRadius: 12,
      fontSize: 17,
      fontWeight: 600,
      textAlign: 'center',
      background: kind === 'filled' ? color : kind === 'tinted' ? hexA(color, 0.14) : 'transparent',
      color: kind === 'filled' ? '#fff' : color,
      ...style,
    }}
  >
    {label}
  </div>
);

/** Small toast under the header ("Now: Work"). */
export const Toast: React.FC<{text: string; p: number; top?: number}> = ({text, p, top = 120}) => (
  <div
    style={{
      position: 'absolute',
      top,
      left: '50%',
      transform: `translate(-50%, ${(1 - p) * -10}px) scale(${0.9 + 0.1 * p})`,
      opacity: p,
      background: 'rgba(28,28,30,0.92)',
      color: '#fff',
      fontSize: 15,
      fontWeight: 600,
      padding: '9px 16px',
      borderRadius: 20,
      boxShadow: '0 8px 24px rgba(0,0,0,0.25)',
      whiteSpace: 'nowrap',
    }}
  >
    {text}
  </div>
);

/** Bottom sheet with a dimmed backdrop; p = 0 hidden, 1 shown. */
export const Sheet: React.FC<{p: number; height: number; title: string; children: React.ReactNode}> = ({p, height, title, children}) => (
  <>
    <div style={{position: 'absolute', inset: 0, background: `rgba(0,0,0,${0.32 * p})`}} />
    <div
      style={{
        position: 'absolute',
        left: 0,
        right: 0,
        bottom: 0,
        height,
        transform: `translateY(${(1 - p) * (height + 20)}px)`,
        background: '#F2F2F7',
        borderRadius: '14px 14px 0 0',
        boxShadow: '0 -4px 30px rgba(0,0,0,0.2)',
        fontFamily: font,
      }}
    >
      <div style={{width: 36, height: 5, borderRadius: 3, background: '#C7C7CC', margin: '6px auto 0'}} />
      <div style={{display: 'flex', alignItems: 'center', justifyContent: 'center', position: 'relative', padding: '10px 16px 4px'}}>
        <span style={{fontSize: 17, fontWeight: 600}}>{title}</span>
        <span style={{position: 'absolute', right: 16, color: '#0A84FF', fontSize: 17}}>Close</span>
      </div>
      {children}
    </div>
  </>
);

/** Centered iOS alert; p = 0 hidden, 1 shown. */
export const Alert: React.FC<{p: number; title: string; message: string; cancel: string; ok: string; okHot?: number}> = ({
  p,
  title,
  message,
  cancel,
  ok,
  okHot = 0,
}) => (
  <>
    <div style={{position: 'absolute', inset: 0, background: `rgba(0,0,0,${0.3 * p})`}} />
    <div
      style={{
        position: 'absolute',
        left: '50%',
        top: '50%',
        width: 270,
        transform: `translate(-50%, -50%) scale(${0.85 + 0.15 * p})`,
        opacity: p,
        background: 'rgba(250,250,250,0.98)',
        borderRadius: 14,
        overflow: 'hidden',
        fontFamily: font,
        textAlign: 'center',
        boxShadow: '0 10px 40px rgba(0,0,0,0.25)',
      }}
    >
      <div style={{padding: '18px 16px 6px', fontSize: 17, fontWeight: 600}}>{title}</div>
      <div style={{padding: '0 16px 16px', fontSize: 13, lineHeight: 1.3, color: '#1c1c1e'}}>{message}</div>
      <div style={{display: 'flex', borderTop: '1px solid rgba(60,60,67,0.25)'}}>
        <div style={{flex: 1, padding: '12px 0', fontSize: 17, color: '#0A84FF', borderRight: '1px solid rgba(60,60,67,0.25)'}}>{cancel}</div>
        <div
          style={{
            flex: 1,
            padding: '12px 0',
            fontSize: 17,
            color: '#0A84FF',
            fontWeight: 600,
            background: `rgba(0,0,0,${0.08 * okHot})`,
          }}
        >
          {ok}
        </div>
      </div>
    </div>
  </>
);

export const Bubble: React.FC<{me?: boolean; children: React.ReactNode; by?: string; p?: number; style?: React.CSSProperties}> = ({
  me,
  children,
  by,
  p = 1,
  style,
}) => (
  <div
    style={{
      display: 'flex',
      flexDirection: 'column',
      alignItems: me ? 'flex-end' : 'flex-start',
      opacity: p,
      transform: `translateY(${(1 - p) * 10}px) scale(${0.96 + 0.04 * p})`,
      transformOrigin: me ? 'right bottom' : 'left bottom',
      ...style,
    }}
  >
    <div
      style={{
        maxWidth: '82%',
        padding: '10px 14px',
        borderRadius: 18,
        borderBottomRightRadius: me ? 5 : 18,
        borderBottomLeftRadius: me ? 18 : 5,
        background: me ? '#0A84FF' : '#E9E9EB',
        color: me ? '#fff' : '#000',
        fontSize: 16,
        lineHeight: 1.32,
      }}
    >
      {children}
    </div>
    {by && <div style={{fontSize: 11, color: '#6E6E73', marginTop: 4, padding: '0 6px'}}>{by}</div>}
  </div>
);

/** A translucent finger tap, visible for `dur` seconds from `start`; `hold` grows a ring (long-press). */
export const Touch: React.FC<{x: number; y: number; t: number; start: number; dur: number; hold?: boolean}> = ({x, y, t, start, dur, hold}) => {
  if (t < start || t > start + dur) return null;
  const a = Math.min(prog(t, start, start + 0.12, out), 1 - prog(t, start + dur - 0.15, start + dur, out));
  const ring = hold ? prog(t, start, start + dur, out) : 0;
  return (
    <div style={{position: 'absolute', left: x, top: y, width: 0, height: 0, pointerEvents: 'none'}}>
      <div
        style={{
          position: 'absolute',
          left: -22,
          top: -22,
          width: 44,
          height: 44,
          borderRadius: '50%',
          background: 'rgba(255,255,255,0.55)',
          boxShadow: '0 0 0 2px rgba(0,0,0,0.25), 0 2px 10px rgba(0,0,0,0.3)',
          opacity: a,
        }}
      />
      {hold && (
        <div
          style={{
            position: 'absolute',
            left: -22,
            top: -22,
            width: 44,
            height: 44,
            borderRadius: '50%',
            border: '3px solid rgba(255,255,255,0.9)',
            opacity: a * (1 - ring * 0.6),
            transform: `scale(${1 + ring * 0.9})`,
          }}
        />
      )}
    </div>
  );
};

/** Three-dot "thinking" indicator. */
export const Thinking: React.FC<{text: string; t: number; p?: number}> = ({text, t, p = 1}) => (
  <div style={{display: 'flex', alignItems: 'center', gap: 8, fontSize: 13, color: '#6E6E73', opacity: p, padding: '2px 6px'}}>
    <div style={{display: 'flex', gap: 3}}>
      {[0, 1, 2].map((i) => (
        <div
          key={i}
          style={{
            width: 6,
            height: 6,
            borderRadius: '50%',
            background: '#8E8E93',
            opacity: 0.35 + 0.65 * Math.max(0, Math.sin(t * 5 - i * 0.9)),
          }}
        />
      ))}
    </div>
    <span>{text}</span>
  </div>
);

export const Spacer: React.FC = () => <div style={{flex: 1}} />;
export {back, prog};
