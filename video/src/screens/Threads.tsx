import React from 'react';
import {byId, palette} from '../theme';
import {prog, rise, out} from '../anim';
import {Avatar, Chevron, Group, Header, NavBar, Row, Screen, StatusBar, TabBar} from '../ui';

const threads = [
  {title: 'Holiday plan', preview: 'Done. I drafted a 1–7 October stay in Comporta…', when: 'Now', by: ['personal', 'work']},
  {title: 'Inbox triage', preview: '12 new emails. Two need you today: the vendor…', when: '9:12', by: ['work']},
  {title: 'Weekend recipes', preview: 'Three one-pot dinners under 30 minutes…', when: 'Yesterday', by: ['personal']},
  {title: 'Release notes draft', preview: 'Here is the 0.3.0 summary in plain language…', when: 'Mon', by: ['team', 'work']},
];

export const ThreadList: React.FC<{t: number}> = ({t}) => (
  <Screen>
    <StatusBar />
    <Header acc={byId('personal')} index={0} />
    <NavBar title="Chats" right="＋" large />
    <div style={{fontSize: 13, color: '#6E6E73', padding: '0 32px 10px', lineHeight: 1.3}}>
      Switch mode: messages are answered by the active account (Personal). Change accounts from the header.
    </div>
    <Group>
      {threads.map((th, i) => (
        <Row key={th.title} last={i === threads.length - 1} height={72} style={rise(prog(t, 0.1 + i * 0.1, 0.5 + i * 0.1, out), 10)}>
          <div style={{flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: 4}}>
            <div style={{display: 'flex', justifyContent: 'space-between', alignItems: 'baseline'}}>
              <span style={{fontSize: 17, fontWeight: 600}}>{th.title}</span>
              <span style={{fontSize: 13, color: '#8E8E93'}}>{th.when}</span>
            </div>
            <span style={{fontSize: 14, color: '#6E6E73', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis'}}>{th.preview}</span>
            <div style={{display: 'flex', gap: 4, alignItems: 'center'}}>
              {th.by.map((id) => (
                <Avatar key={id} acc={byId(id)} size={16} status={false} />
              ))}
              <span style={{fontSize: 11, color: palette[byId(th.by[th.by.length - 1]).color], fontWeight: 600, marginLeft: 2}}>
                Answered by {byId(th.by[th.by.length - 1]).label}
              </span>
            </div>
          </div>
          <Chevron />
        </Row>
      ))}
    </Group>
    <div style={{flex: 1}} />
    <TabBar active="chat" />
  </Screen>
);
