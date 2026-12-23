import React from 'react';
import {accounts, byId, hexA, palette} from '../theme';
import {prog, rise, typed, out} from '../anim';
import {Avatar, Badge, Chevron, Group, Header, NavBar, Row, Screen, StatusBar, TabBar, Toggle, Touch} from '../ui';

const AddForm: React.FC<{t: number}> = ({t}) => {
  const label = typed('Work', t, 0.5, 1.1);
  const selected = t >= 1.55 ? 1 : 0;
  return (
    <Screen>
      <StatusBar />
      <NavBar title="Add account" left="Cancel" />
      <Group header="Account">
        <Row>
          <span style={{fontSize: 17, color: label ? '#000' : '#8E8E93', flex: 1}}>
            {label || 'Label, e.g. Personal or Work'}
            {t > 0.3 && t < 1.5 && Math.floor(t * 2.5) % 2 === 0 && (
              <span style={{display: 'inline-block', width: 2, height: 19, background: '#0A84FF', verticalAlign: 'text-bottom', marginLeft: 1}} />
            )}
          </span>
        </Row>
        <Row last>
          <div style={{display: 'flex', gap: 12, padding: '4px 0'}}>
            {palette.map((c, i) => (
              <div key={c} style={{width: 30, height: 30, borderRadius: '50%', background: c, display: 'flex', alignItems: 'center', justifyContent: 'center'}}>
                {i === selected && (
                  <svg width="14" height="12" viewBox="0 0 14 12">
                    <path d="M1.5 6.5 L5 10 L12.5 1.5" stroke="#fff" strokeWidth="2.6" fill="none" strokeLinecap="round" strokeLinejoin="round" />
                  </svg>
                )}
              </div>
            ))}
          </div>
        </Row>
      </Group>
      <Group footer="A demo account uses a mock page with no network, to try switching without a real account." style={{marginTop: 18}}>
        <Row last>
          <span style={{fontSize: 17, flex: 1}}>Demo account (offline)</span>
          <Toggle on={false} />
        </Row>
      </Group>
      <Group style={{marginTop: 18}}>
        <Row>
          <svg width="22" height="22" viewBox="0 0 24 24">
            <circle cx="9" cy="8" r="4" fill="#0A84FF" />
            <path d="M2 20c0-4 3.1-6.5 7-6.5s7 2.5 7 6.5z" fill="#0A84FF" />
            <path d="M17 10.5h5M19 8.5v4" stroke="#0A84FF" strokeWidth="1.8" strokeLinecap="round" />
          </svg>
          <span style={{fontSize: 17, color: '#0A84FF', flex: 1}}>Continue to muse.ai login</span>
        </Row>
        <Row last>
          <svg width="22" height="22" viewBox="0 0 24 24">
            <rect x="5" y="4" width="14" height="17" rx="2.5" stroke="#0A84FF" strokeWidth="1.8" fill="none" />
            <rect x="9" y="2.5" width="6" height="3.5" rx="1" fill="#0A84FF" />
          </svg>
          <span style={{fontSize: 17, color: '#0A84FF', flex: 1}}>Paste cookies instead</span>
        </Row>
      </Group>
      <Touch x={111} y={165} t={t} start={1.35} dur={0.32} />
      <Touch x={200} y={372} t={t} start={2.0} dur={0.32} />
    </Screen>
  );
};

const AccountsList: React.FC<{t: number}> = ({t}) => {
  const active = byId('personal');
  return (
    <Screen>
      <StatusBar />
      <Header acc={active} index={0} />
      <NavBar title="Accounts" right="+" large />
      <Group header="4 of 10 accounts" footer="Touch and hold, then drag to reorder. This order is used by the switcher and when swiping the header.">
        {accounts.map((a, i) => {
          const p = prog(t, 0.05 + i * 0.12, 0.45 + i * 0.12, out);
          const hot = a.id === 'work' ? Math.min(prog(t, 0.4, 0.8), 1 - prog(t, 1.9, 2.5)) : 0;
          return (
            <Row key={a.id} last={i === accounts.length - 1} inset={68} style={{...rise(p, 10), background: hexA(palette[1], 0.16 * hot), height: 64}}>
              <Avatar acc={a} size={40} />
              <div style={{flex: 1, display: 'flex', flexDirection: 'column', gap: 3, minWidth: 0}}>
                <span style={{fontSize: 17, fontWeight: a.id === active.id ? 600 : 400}}>{a.label}</span>
                <div style={{display: 'flex', alignItems: 'center', gap: 8}}>
                  <Badge state={a.state} />
                  <span style={{fontSize: 12, color: '#8E8E93'}}>{a.used}</span>
                </div>
              </div>
              {a.id === active.id && (
                <svg width="22" height="22" viewBox="0 0 22 22">
                  <circle cx="11" cy="11" r="11" fill="#0A84FF" />
                  <path d="M6 11.5 L9.5 15 L16 7.5" stroke="#fff" strokeWidth="2.4" fill="none" strokeLinecap="round" strokeLinejoin="round" />
                </svg>
              )}
              <Chevron />
            </Row>
          );
        })}
      </Group>
      <div style={{flex: 1}} />
      <TabBar active="accounts" />
    </Screen>
  );
};

export const AccountsScene: React.FC<{t: number}> = ({t}) => (
  <>
    <div style={{position: 'absolute', inset: 0, opacity: 1 - prog(t, 2.45, 2.8)}}>
      <AddForm t={t} />
    </div>
    <div style={{position: 'absolute', inset: 0, opacity: prog(t, 2.55, 2.9)}}>
      <AccountsList t={t - 2.6} />
    </div>
  </>
);
