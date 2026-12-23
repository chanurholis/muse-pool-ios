import React from 'react';
import {byId} from '../theme';
import {prog, back, typed, window} from '../anim';
import {Alert, Bubble, Header, NavBar, Screen, StatusBar, TabBar, Thinking, Touch} from '../ui';
import {Composer, SystemNote} from './common';

export const HandoffScene: React.FC<{t: number}> = ({t}) => {
  const personal = byId('personal');
  const work = byId('work');
  const switched = prog(t, 0.9, 1.25);
  const draft = typed('Book the first week there.', t, 1.7, 2.9);
  const sent = t >= 4.6;
  const alert = Math.min(prog(t, 3.05, 3.4, back), 1 - prog(t, 4.45, 4.7));
  const okHot = window(t, 4.2, 4.5, 0.08);
  return (
    <Screen>
      <StatusBar />
      <div style={{position: 'relative', flex: 'none'}}>
        <Header acc={personal} index={t >= 1.0 ? 1 : 0} />
        <div style={{position: 'absolute', inset: 0, opacity: switched}}>
          <Header acc={work} index={1} />
        </div>
      </div>
      <NavBar title="Holiday plan" left="‹ Chats" right="···" />
      <div style={{flex: 1, display: 'flex', flexDirection: 'column', justifyContent: 'flex-end', gap: 10, padding: '8px 12px 10px', overflow: 'hidden'}}>
        <Bubble me>Find me a quiet beach town in Portugal for October.</Bubble>
        <Bubble by="Answered by Personal">
          Comporta is the quietest pick: wide dunes, a handful of guesthouses, and still warm in late October.
        </Bubble>
        {sent && <SystemNote text="Switched to Work · 2 messages sent as context" p={prog(t, 4.6, 4.9)} />}
        {sent && (
          <Bubble me p={prog(t, 4.6, 4.9)}>
            Book the first week there.
          </Bubble>
        )}
        {t >= 4.75 && t < 5.8 && <Thinking text="Sending 2 context messages to Work…" t={t} p={window(t, 4.75, 5.8, 0.15)} />}
        {t >= 5.8 && t < 6.9 && <Thinking text="Work is thinking…" t={t} p={window(t, 5.8, 6.9, 0.15)} />}
        {t >= 6.9 && (
          <Bubble by="Answered by Work" p={prog(t, 6.9, 7.3)}>
            Done. I drafted a 1–7 October stay in Comporta and shortlisted two guesthouses. Want me to hold one?
          </Bubble>
        )}
      </div>
      <Composer text={sent ? '' : draft} caret={!sent && t > 1.6 && t < 3.0} />
      <TabBar active="chat" />
      <Alert
        p={alert}
        title="Continue on Work?"
        message="Another account answered this conversation last. The last 2 messages will be sent to Work as context so the reply stays coherent."
        cancel="Cancel"
        ok="Send with context"
        okHot={okHot}
      />
      <Touch x={359} y={852 - 83 - 29} t={t} start={2.95} dur={0.3} />
      <Touch x={196 + 68} y={426 + 52} t={t} start={4.25} dur={0.3} />
    </Screen>
  );
};
