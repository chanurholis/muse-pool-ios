import React from 'react';
import {blend, byId, hexA, stateInfo} from '../theme';
import {prog, out, window} from '../anim';
import {Button, Header, NavBar, Screen, StatusBar, TabBar, Toast, Touch} from '../ui';
import {AccountTag, WebChat} from './common';

const Card: React.FC<{acc: string; title: string; summary: string; when: string; collapse?: number; hot?: number}> = ({acc, title, summary, when, collapse = 0, hot = 0}) => (
  <div style={{margin: '0 16px 12px', opacity: 1 - collapse, maxHeight: (1 - collapse) * 190, overflow: 'hidden', transform: `scale(${1 - collapse * 0.06})`}}>
    <div style={{background: '#fff', borderRadius: 12, padding: '12px 14px 12px', display: 'flex', flexDirection: 'column', gap: 8}}>
      <div style={{display: 'flex', alignItems: 'center', justifyContent: 'space-between'}}>
        <AccountTag id={acc} />
        <span style={{fontSize: 12, color: '#8E8E93'}}>{when}</span>
      </div>
      <div style={{fontSize: 17, fontWeight: 600, lineHeight: 1.25}}>{title}</div>
      <div style={{fontSize: 15, color: '#6E6E73'}}>{summary}</div>
      <div style={{display: 'flex', gap: 8, marginTop: 4}}>
        <Button label="Allow once" kind="tinted" style={{flex: 1, padding: '9px 0', fontSize: 15, background: hexA('#0A84FF', 0.14 + 0.2 * hot)}} />
        <Button label="Always" kind="tinted" style={{flex: 1, padding: '9px 0', fontSize: 15}} />
        <Button label="Deny" kind="tinted" color="#FF453A" style={{flex: 1, padding: '9px 0', fontSize: 15}} />
      </div>
    </div>
  </div>
);

const ApprovalsList: React.FC<{t: number}> = ({t}) => (
  <Screen>
    <StatusBar />
    <NavBar title="Approvals" right="Close" />
    <div style={{fontSize: 13, color: '#6E6E73', padding: '4px 32px 12px', lineHeight: 1.3}}>
      Permission requests from Muse across all accounts. Decisions go back to the account that asked.
    </div>
    <Card acc="work" title="Muse wants to send an email" summary="to editor@example.com · subject “Friday deck v2”" when="just now" collapse={prog(t, 1.95, 2.4)} hot={window(t, 1.6, 1.9, 0.08)} />
    <Card acc="personal" title="Muse wants to read a web page" summary="news.ycombinator.com" when="4 min ago" />
    <Card acc="team" title="Muse wants to run a shell command" summary="git log --since=yesterday" when="12 min ago" />
    <Toast text="Approved for Work" p={window(t, 2.3, 3.4, 0.2)} top={700} />
    <Touch x={88} y={262} t={t} start={1.6} dur={0.32} />
  </Screen>
);

const ExpiredBanner: React.FC<{t: number}> = ({t}) => {
  const trial = byId('trial');
  const p = prog(t, 0.3, 0.7, out);
  return (
    <Screen>
      <StatusBar />
      <Header acc={trial} index={2} />
      <div style={{position: 'relative', flex: 1, display: 'flex', flexDirection: 'column'}}>
        <div
          style={{
            flex: 'none',
            display: 'flex',
            alignItems: 'center',
            gap: 10,
            padding: `${10 * p}px 14px`,
            maxHeight: p * 60,
            overflow: 'hidden',
            background: blend(stateInfo.auth.color, 0.14),
            borderBottom: `1px solid ${hexA(stateInfo.auth.color, 0.3)}`,
            opacity: p,
          }}
        >
          <svg width="20" height="20" viewBox="0 0 20 20">
            <path d="M10 2 L18.5 17 H1.5 Z" fill={stateInfo.auth.color} />
            <path d="M10 7.5v4.5M10 14.5v.5" stroke="#fff" strokeWidth="2" strokeLinecap="round" />
          </svg>
          <span style={{fontSize: 14, flex: 1, lineHeight: 1.25}}>Trial's session has expired.</span>
          <span style={{fontSize: 15, fontWeight: 600, color: '#0A84FF', whiteSpace: 'nowrap'}}>Log in again</span>
        </div>
        <div style={{flex: 1, position: 'relative'}}>
          <WebChat acc={trial} />
        </div>
      </div>
      <TabBar active="chat" />
    </Screen>
  );
};

export const ApprovalsScene: React.FC<{t: number}> = ({t}) => (
  <>
    <div style={{position: 'absolute', inset: 0, opacity: 1 - prog(t, 3.5, 3.85)}}>
      <ApprovalsList t={t} />
    </div>
    <div style={{position: 'absolute', inset: 0, opacity: prog(t, 3.6, 3.95)}}>
      <ExpiredBanner t={t - 3.6} />
    </div>
  </>
);
