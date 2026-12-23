import React from 'react';
import {Acc, byId, font, hexA, palette} from '../theme';
import {Bubble} from '../ui';

/** Mock of the official muse.ai web app as shown inside the per-account WKWebView (Phase 1 chat). */
export const WebChat: React.FC<{acc: Acc; t?: number}> = ({acc}) => {
  const content =
    acc.id === 'personal'
      ? [
          {me: true, text: 'Plan a relaxed Lisbon weekend for two.'},
          {me: false, text: 'Friday: Alfama at sunset and dinner in Mouraria. Saturday: LX Factory, then a slow ride on tram 28. Sunday: pastéis in Belém.'},
          {me: true, text: 'Add a day trip to Sintra.'},
        ]
      : acc.id === 'work'
        ? [
            {me: true, text: 'Draft a one-paragraph Q1 roadmap summary.'},
            {me: false, text: 'Q1 focuses on shipping the native client, hardening account isolation and cutting cold-start time by half. Two hires close the mobile gap.'},
          ]
        : [
            {me: true, text: 'What changed in the project this week?'},
            {me: false, text: 'Three merged pull requests and one open review. Nothing is blocked.'},
          ];
  return (
    <div style={{position: 'absolute', inset: 0, background: '#fff', fontFamily: font, display: 'flex', flexDirection: 'column'}}>
      <div style={{height: 46, display: 'flex', alignItems: 'center', justifyContent: 'center', position: 'relative', borderBottom: '1px solid #ECECEE'}}>
        <span style={{fontSize: 17, fontWeight: 700, letterSpacing: -0.2}}>Muse</span>
        <svg width="22" height="22" viewBox="0 0 24 24" style={{position: 'absolute', right: 16}}>
          <path d="M4 20h4l11-11-4-4L4 16z" stroke="#1c1c1e" strokeWidth="1.8" fill="none" strokeLinejoin="round" />
        </svg>
        <svg width="22" height="22" viewBox="0 0 24 24" style={{position: 'absolute', left: 16}}>
          <path d="M4 7h16M4 12h16M4 17h10" stroke="#1c1c1e" strokeWidth="1.9" strokeLinecap="round" />
        </svg>
      </div>
      <div style={{flex: 1, padding: '14px 12px', display: 'flex', flexDirection: 'column', gap: 10, justifyContent: 'flex-end'}}>
        {content.map((m, i) => (
          <Bubble key={i} me={m.me}>
            {m.text}
          </Bubble>
        ))}
      </div>
      <div style={{padding: '8px 12px 12px', display: 'flex', alignItems: 'center', gap: 8}}>
        <div style={{width: 34, height: 34, borderRadius: '50%', background: '#F2F2F7', display: 'flex', alignItems: 'center', justifyContent: 'center', color: '#1c1c1e', fontSize: 22, lineHeight: 1}}>
          +
        </div>
        <div style={{flex: 1, height: 40, borderRadius: 20, border: '1px solid #D1D1D6', display: 'flex', alignItems: 'center', padding: '0 14px', color: '#8E8E93', fontSize: 16}}>
          Message Muse…
        </div>
        <div style={{width: 34, height: 34, borderRadius: '50%', background: '#1c1c1e', display: 'flex', alignItems: 'center', justifyContent: 'center'}}>
          <svg width="16" height="16" viewBox="0 0 16 16">
            <rect x="6" y="1.5" width="4" height="8" rx="2" fill="#fff" />
            <path d="M3.5 7.5a4.5 4.5 0 0 0 9 0M8 12v2.5" stroke="#fff" strokeWidth="1.5" fill="none" strokeLinecap="round" />
          </svg>
        </div>
      </div>
    </div>
  );
};

/** Native-chat composer (Phase 2). */
export const Composer: React.FC<{text: string; caret?: boolean}> = ({text, caret}) => (
  <div style={{flex: 'none', display: 'flex', alignItems: 'flex-end', gap: 8, padding: '8px 12px 10px', borderTop: '1px solid rgba(60,60,67,0.18)', background: '#F9F9F9'}}>
    <div
      style={{
        flex: 1,
        minHeight: 38,
        borderRadius: 19,
        border: '1px solid #D1D1D6',
        background: '#fff',
        display: 'flex',
        alignItems: 'center',
        padding: '0 14px',
        fontSize: 16,
        color: text ? '#000' : '#8E8E93',
      }}
    >
      {text || 'Write a message…'}
      {caret && <span style={{display: 'inline-block', width: 2, height: 18, background: '#0A84FF', marginLeft: 1}} />}
    </div>
    <div
      style={{
        width: 36,
        height: 36,
        borderRadius: '50%',
        background: text ? '#0A84FF' : '#C7C7CC',
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'center',
      }}
    >
      <svg width="18" height="18" viewBox="0 0 18 18">
        <path d="M9 15V3M4 8l5-5 5 5" stroke="#fff" strokeWidth="2.4" fill="none" strokeLinecap="round" strokeLinejoin="round" />
      </svg>
    </div>
  </div>
);

export const SystemNote: React.FC<{text: string; p?: number; color?: string}> = ({text, p = 1, color = '#6E6E73'}) => (
  <div style={{textAlign: 'center', fontSize: 12, color, opacity: p, padding: '2px 20px', fontWeight: 500}}>{text}</div>
);

export const AccountTag: React.FC<{id: string}> = ({id}) => {
  const a = byId(id);
  return (
    <span
      style={{
        display: 'inline-flex',
        alignItems: 'center',
        gap: 6,
        fontSize: 12,
        fontWeight: 600,
        color: palette[a.color],
        background: hexA(palette[a.color], 0.14),
        padding: '3px 9px 3px 4px',
        borderRadius: 999,
      }}
    >
      <span style={{width: 16, height: 16, borderRadius: '50%', background: palette[a.color], color: '#fff', fontSize: 9, fontWeight: 700, display: 'inline-flex', alignItems: 'center', justifyContent: 'center'}}>
        {a.initials}
      </span>
      {a.label}
    </span>
  );
};
