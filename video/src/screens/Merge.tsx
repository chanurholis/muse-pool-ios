import React from 'react';
import {byId, stateInfo} from '../theme';
import {prog, window} from '../anim';
import {Bubble, Chevron, Group, Header, NavBar, Row, Screen, StatusBar, TabBar, Thinking, Toggle, Touch} from '../ui';
import {Composer, SystemNote} from './common';

const Settings: React.FC<{t: number}> = ({t}) => {
  const merged = prog(t, 1.05, 1.3);
  return (
    <Screen>
      <StatusBar />
      <Header acc={byId('work')} index={1} />
      <NavBar title="Settings" large />
      <Group header="Pool" footer="Native chat talks to the muse.ai gateway directly (unofficial protocol, may change). Merge mode and failover apply to native chat only; account priorities are set in the account detail.">
        <Row>
          <span style={{fontSize: 17, flex: 1}}>Mode</span>
          <span style={{fontSize: 17, color: '#8E8E93', position: 'relative'}}>
            <span style={{opacity: 1 - merged}}>Switch (one active account)</span>
            <span style={{position: 'absolute', right: 0, top: 0, opacity: merged, whiteSpace: 'nowrap'}}>Merge (automatic)</span>
          </span>
          <svg width="12" height="18" viewBox="0 0 12 18">
            <path d="M2 7 L6 3 L10 7M2 11 L6 15 L10 11" stroke="#C7C7CC" strokeWidth="2" fill="none" strokeLinecap="round" strokeLinejoin="round" />
          </svg>
        </Row>
        <Row>
          <span style={{fontSize: 17, flex: 1}}>Strategy</span>
          <span style={{fontSize: 17, color: '#8E8E93'}}>Priority</span>
          <svg width="12" height="18" viewBox="0 0 12 18">
            <path d="M2 7 L6 3 L10 7M2 11 L6 15 L10 11" stroke="#C7C7CC" strokeWidth="2" fill="none" strokeLinecap="round" strokeLinejoin="round" />
          </svg>
        </Row>
        <Row>
          <span style={{fontSize: 17, flex: 1}}>Native chat (no web view)</span>
          <Toggle on />
        </Row>
        <Row last>
          <span style={{fontSize: 17, flex: 1}}>Confirm before handing over context</span>
          <Toggle on />
        </Row>
      </Group>
      <Group header="On launch" style={{marginTop: 6}}>
        <Row>
          <span style={{fontSize: 17, flex: 1}}>Account on launch</span>
          <span style={{fontSize: 17, color: '#8E8E93'}}>Last used account</span>
          <Chevron />
        </Row>
        <Row last>
          <span style={{fontSize: 17, flex: 1}}>Accounts kept ready: 3</span>
          <div style={{display: 'flex', background: '#E9E9EB', borderRadius: 8, overflow: 'hidden', fontSize: 20, color: '#1c1c1e'}}>
            <span style={{padding: '2px 14px', borderRight: '1px solid #D1D1D6'}}>−</span>
            <span style={{padding: '2px 14px'}}>+</span>
          </div>
        </Row>
      </Group>
      <div style={{flex: 1}} />
      <TabBar active="settings" />
      <Touch x={300} y={252} t={t} start={0.85} dur={0.32} />
    </Screen>
  );
};

const MergeChat: React.FC<{t: number}> = ({t}) => {
  const work = byId('work');
  const redirected = t >= 1.5;
  return (
    <Screen>
      <StatusBar />
      <Header acc={work} index={1} detail="Merge · priority" />
      <NavBar title="Inbox triage" left="‹ Chats" right="···" />
      <div style={{flex: 1, display: 'flex', flexDirection: 'column', justifyContent: 'flex-end', gap: 10, padding: '8px 12px 10px', overflow: 'hidden'}}>
        <Bubble by="Answered by Personal">Yesterday's inbox is clear. Two newsletters archived.</Bubble>
        <Bubble me p={prog(t, 0.2, 0.5)}>
          Summarize today's inbox.
        </Bubble>
        {redirected && (
          <SystemNote text="Redirected from Trial: login expired" color={stateInfo.auth.color} p={prog(t, 1.5, 1.8)} />
        )}
        {t >= 0.5 && t < 1.5 && <Thinking text="Connecting to Trial…" t={t} p={window(t, 0.5, 1.5, 0.15)} />}
        {t >= 1.5 && t < 2.7 && <Thinking text="Redirected to Work: login expired" t={t} p={window(t, 1.5, 2.7, 0.15)} />}
        {t >= 2.7 && t < 3.9 && <Thinking text="Work is thinking…" t={t} p={window(t, 2.7, 3.9, 0.15)} />}
        {t >= 3.9 && (
          <Bubble by="Answered by Work" p={prog(t, 3.9, 4.3)}>
            12 new emails. Two need you today: the vendor contract and Friday's deck. The rest can wait until Monday.
          </Bubble>
        )}
      </div>
      <Composer text="" />
      <TabBar active="chat" />
    </Screen>
  );
};

export const MergeScene: React.FC<{t: number}> = ({t}) => (
  <>
    <div style={{position: 'absolute', inset: 0, opacity: 1 - prog(t, 2.6, 2.95)}}>
      <Settings t={t} />
    </div>
    <div style={{position: 'absolute', inset: 0, opacity: prog(t, 2.7, 3.05)}}>
      <MergeChat t={t - 2.8} />
    </div>
  </>
);
