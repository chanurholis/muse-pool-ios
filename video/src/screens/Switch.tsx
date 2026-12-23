import React from 'react';
import {accounts, byId} from '../theme';
import {prog, back, window} from '../anim';
import {Avatar, Badge, Group, Header, Row, Screen, Sheet, StatusBar, TabBar, Toast, Touch} from '../ui';
import {WebChat} from './common';

const SHEET_H = 452;

export const SwitchScene: React.FC<{t: number}> = ({t}) => {
  const personal = byId('personal');
  const work = byId('work');
  const switched = prog(t, 3.05, 3.4);
  const sheet = Math.min(prog(t, 1.3, 1.85, back), 1 - prog(t, 2.9, 3.25));
  const toast = window(t, 3.35, 5.0, 0.25);
  const chevronIndex = t >= 3.1 ? 1 : 0;
  return (
    <Screen>
      <StatusBar />
      <div style={{position: 'relative', flex: 'none'}}>
        <Header acc={personal} index={chevronIndex} />
        <div style={{position: 'absolute', inset: 0, opacity: switched}}>
          <Header acc={work} index={chevronIndex} />
        </div>
      </div>
      <div style={{flex: 1, position: 'relative'}}>
        <WebChat acc={personal} />
        <div style={{position: 'absolute', inset: 0, opacity: switched}}>
          <WebChat acc={work} />
        </div>
      </div>
      <TabBar active="chat" />
      <Toast text="Now: Work" p={toast} />
      <Sheet p={sheet} height={SHEET_H} title="Switch account">
        <Group style={{marginTop: 6}}>
          {accounts.map((a, i) => {
            const isActive = a.id === (t >= 3.1 ? 'work' : 'personal');
            return (
              <Row key={a.id} last={i === accounts.length - 1} inset={68} height={56}>
                <Avatar acc={a} size={40} />
                <div style={{flex: 1, display: 'flex', flexDirection: 'column', gap: 2}}>
                  <span style={{fontSize: 17, fontWeight: isActive ? 600 : 400}}>{a.label}</span>
                  <Badge state={a.state} detail={a.state === 'cooldown' ? 'cooldown ends in 1 minute' : undefined} />
                </div>
                {isActive && (
                  <svg width="18" height="14" viewBox="0 0 18 14">
                    <path d="M2 7.5 L6.5 12 L16 2" stroke="#0A84FF" strokeWidth="2.6" fill="none" strokeLinecap="round" strokeLinejoin="round" />
                  </svg>
                )}
              </Row>
            );
          })}
        </Group>
        <Group style={{marginTop: 18}}>
          <Row>
            <span style={{color: '#0A84FF', fontSize: 20, width: 22, textAlign: 'center', lineHeight: 1}}>+</span>
            <span style={{fontSize: 17, color: '#0A84FF'}}>Add account…</span>
          </Row>
          <Row last>
            <svg width="22" height="18" viewBox="0 0 22 18">
              <path d="M2 4h18M2 9h18M2 14h18" stroke="#0A84FF" strokeWidth="1.8" strokeLinecap="round" />
              <circle cx="7" cy="4" r="2.4" fill="#F2F2F7" stroke="#0A84FF" strokeWidth="1.8" />
              <circle cx="15" cy="9" r="2.4" fill="#F2F2F7" stroke="#0A84FF" strokeWidth="1.8" />
              <circle cx="9" cy="14" r="2.4" fill="#F2F2F7" stroke="#0A84FF" strokeWidth="1.8" />
            </svg>
            <span style={{fontSize: 17, color: '#0A84FF'}}>Manage accounts</span>
          </Row>
        </Group>
      </Sheet>
      <Touch x={35} y={81} t={t} start={0.45} dur={0.85} hold />
      <Touch x={196} y={852 - SHEET_H + 58 + 56 + 28} t={t} start={2.55} dur={0.32} />
    </Screen>
  );
};
