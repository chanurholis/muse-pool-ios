import React from 'react';
import {accounts, byId, font, hexA, palette, stateInfo} from '../theme';
import {prog, out, back} from '../anim';
import {Avatar, HomeIndicator, Screen, StatusBar, Touch, Button, Header, TabBar} from '../ui';
import {WebChat} from './common';

const icons: {name: string; bg: string}[] = [
  {name: 'Messages', bg: 'linear-gradient(180deg,#5AF575,#1FC94A)'},
  {name: 'Calendar', bg: '#fff'},
  {name: 'Photos', bg: '#fff'},
  {name: 'Camera', bg: 'linear-gradient(180deg,#8E8E93,#5C5C61)'},
  {name: 'Maps', bg: 'linear-gradient(180deg,#9BD8F4,#4FB36E)'},
  {name: 'Weather', bg: 'linear-gradient(180deg,#3F9BFF,#1E63D8)'},
  {name: 'Notes', bg: 'linear-gradient(180deg,#FFF6B0,#FFE262)'},
  {name: 'Reminders', bg: '#fff'},
  {name: 'Clock', bg: '#000'},
  {name: 'Music', bg: 'linear-gradient(180deg,#FF6F6F,#FA3A4C)'},
  {name: 'Shortcuts', bg: 'linear-gradient(135deg,#FF4B7A,#7B4DFF 60%,#3B9BFF)'},
  {name: 'Files', bg: 'linear-gradient(180deg,#5AB9FF,#1E7CF0)'},
];

const HomeScreen: React.FC<{t: number}> = ({t}) => {
  const activeIdx = t >= 1.95 ? 1 : 0;
  const active = accounts[activeIdx];
  const flip = prog(t, 1.95, 2.25, out);
  return (
    <Screen bg="linear-gradient(165deg, #1a2b6d 0%, #4b3aa3 45%, #b14b8d 80%, #f08a6e 100%)">
      <StatusBar light />
      <div style={{margin: '14px 16px 0', background: 'rgba(255,255,255,0.94)', borderRadius: 22, padding: '14px 16px 12px', height: 172, boxSizing: 'border-box', fontFamily: font, position: 'relative', overflow: 'hidden'}}>
        <div style={{display: 'flex', alignItems: 'center', justifyContent: 'space-between'}}>
          <span style={{fontSize: 12, fontWeight: 700, letterSpacing: 0.6, textTransform: 'uppercase', color: '#6E6E73'}}>MusePool</span>
          <span style={{fontSize: 11, color: '#8E8E93'}}>Tap: next account</span>
        </div>
        <div style={{display: 'flex', alignItems: 'center', gap: 12, marginTop: 10, transform: `translateY(${(1 - flip) * 6}px)`, opacity: 0.6 + 0.4 * flip}}>
          <Avatar acc={active} size={48} />
          <div style={{display: 'flex', flexDirection: 'column', gap: 3}}>
            <span style={{fontSize: 20, fontWeight: 700, letterSpacing: -0.3}}>{active.label}</span>
            <span style={{fontSize: 13, color: stateInfo[active.state].color, fontWeight: 600}}>Active · {stateInfo[active.state].label}</span>
          </div>
        </div>
        <div style={{display: 'flex', gap: 8, marginTop: 14}}>
          {accounts.map((a, i) => (
            <div key={a.id} style={{display: 'flex', alignItems: 'center', gap: 6, padding: '4px 10px 4px 4px', borderRadius: 999, background: i === activeIdx ? hexA(palette[a.color], 0.18) : '#F2F2F7'}}>
              <Avatar acc={a} size={22} status={false} />
              <span style={{fontSize: 12, fontWeight: 600, color: '#1c1c1e'}}>{a.label.split(' ')[0]}</span>
            </div>
          ))}
        </div>
      </div>
      <div style={{display: 'grid', gridTemplateColumns: 'repeat(4, 1fr)', rowGap: 18, padding: '26px 22px 0'}}>
        {icons.map((ic) => (
          <div key={ic.name} style={{display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 5}}>
            <div style={{width: 60, height: 60, borderRadius: 14, background: ic.bg, boxShadow: '0 4px 12px rgba(0,0,0,0.18)'}} />
            <span style={{fontSize: 11, color: '#fff', fontWeight: 500, textShadow: '0 1px 3px rgba(0,0,0,0.4)'}}>{ic.name}</span>
          </div>
        ))}
      </div>
      <div style={{flex: 1}} />
      <div style={{margin: '0 14px 20px', height: 92, borderRadius: 32, background: 'rgba(255,255,255,0.22)', display: 'flex', alignItems: 'center', justifyContent: 'space-around', padding: '0 10px'}}>
        {['linear-gradient(180deg,#5AF575,#1FC94A)', 'linear-gradient(180deg,#3F9BFF,#1E63D8)', 'linear-gradient(180deg,#FF6F6F,#FA3A4C)', 'linear-gradient(135deg,#4DA3FF,#0A5FD6)'].map((bg, i) => (
          <div key={i} style={{width: 60, height: 60, borderRadius: 14, background: bg, boxShadow: '0 4px 12px rgba(0,0,0,0.18)'}} />
        ))}
      </div>
      <HomeIndicator light />
      <Touch x={200} y={150} t={t} start={1.65} dur={0.3} />
    </Screen>
  );
};

const FaceID: React.FC<{p: number; ok: number}> = ({p, ok}) => (
  <div style={{position: 'relative', width: 92, height: 92}}>
    <svg width="92" height="92" viewBox="0 0 92 92" style={{position: 'absolute', opacity: 1 - ok, transform: `scale(${0.9 + 0.1 * p})`}}>
      <path d="M8 30V18a10 10 0 0 1 10-10h12M62 8h12a10 10 0 0 1 10 10v12M84 62v12a10 10 0 0 1-10 10H62M30 84H18A10 10 0 0 1 8 74V62" stroke="#0A84FF" strokeWidth="5" fill="none" strokeLinecap="round" />
      <path d="M30 36v8M62 36v8M46 36v16h-6" stroke="#0A84FF" strokeWidth="5" fill="none" strokeLinecap="round" strokeLinejoin="round" />
      <path d="M32 60a18 14 0 0 0 28 0" stroke="#0A84FF" strokeWidth="5" fill="none" strokeLinecap="round" />
    </svg>
    <svg width="92" height="92" viewBox="0 0 92 92" style={{position: 'absolute', opacity: ok, transform: `scale(${0.7 + 0.3 * ok})`}}>
      <circle cx="46" cy="46" r="40" fill="#30D158" />
      <path d="M28 47 L41 60 L66 33" stroke="#fff" strokeWidth="7" fill="none" strokeLinecap="round" strokeLinejoin="round" />
    </svg>
  </div>
);

const Locked: React.FC<{t: number}> = ({t}) => {
  const work = byId('work');
  const appear = prog(t, 0, 0.5, back);
  const ok = prog(t, 1.5, 1.8, out);
  const reveal = prog(t, 2.1, 2.6);
  return (
    <Screen>
      <StatusBar />
      <Header acc={work} index={1} />
      <div style={{flex: 1, position: 'relative'}}>
        <WebChat acc={work} />
      </div>
      <TabBar active="chat" />
      <div style={{position: 'absolute', inset: 0, background: 'rgba(242,242,247,0.97)', backdropFilter: 'blur(24px)', WebkitBackdropFilter: 'blur(24px)', opacity: 1 - reveal, display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', gap: 22, fontFamily: font}}>
        <div style={{opacity: Math.min(1, appear), transform: `scale(${appear})`}}>
          <FaceID p={appear} ok={ok} />
        </div>
        <div style={{fontSize: 22, fontWeight: 600, opacity: Math.min(1, appear)}}>{ok > 0.5 ? 'Unlocked' : 'MusePool is locked'}</div>
        <div style={{width: 200, opacity: Math.min(1, appear) * (1 - ok)}}>
          <Button label="Unlock" kind="tinted" />
        </div>
      </div>
      <Touch x={196} y={520} t={t} start={1.15} dur={0.3} />
    </Screen>
  );
};

export const WidgetScene: React.FC<{t: number}> = ({t}) => (
  <>
    <div style={{position: 'absolute', inset: 0, opacity: 1 - prog(t, 3.5, 3.85)}}>
      <HomeScreen t={t} />
    </div>
    <div style={{position: 'absolute', inset: 0, opacity: prog(t, 3.6, 3.95)}}>
      <Locked t={t - 3.7} />
    </div>
  </>
);
