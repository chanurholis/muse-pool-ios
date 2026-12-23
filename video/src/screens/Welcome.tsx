import React from 'react';
import {Logo} from '../Captions';
import {prog, rise} from '../anim';
import {Button, Screen, Spacer, StatusBar, HomeIndicator} from '../ui';

export const Welcome: React.FC<{t: number}> = ({t}) => (
  <Screen bg="#FFFFFF">
    <StatusBar />
    <div style={{flex: 1, display: 'flex', flexDirection: 'column', alignItems: 'center', padding: '0 24px', position: 'relative'}}>
      <Spacer />
      <div style={rise(prog(t, 0.1, 0.8), 24)}>
        <Logo size={96} />
      </div>
      <div style={{...rise(prog(t, 0.3, 1.0), 24), textAlign: 'center', marginTop: 22}}>
        <div style={{fontSize: 34, fontWeight: 700, letterSpacing: -0.5}}>MusePool</div>
        <div style={{fontSize: 17, color: '#6E6E73', marginTop: 10, lineHeight: 1.35, padding: '0 10px'}}>
          Several muse.ai accounts in one app. Long-press the avatar in the header to switch accounts at any time.
        </div>
      </div>
      <Spacer />
      <div style={{width: '100%', display: 'flex', flexDirection: 'column', gap: 12, ...rise(prog(t, 0.6, 1.3), 24)}}>
        <Button label="Add a muse.ai account" />
        <Button label="Try demo mode (offline)" kind="tinted" />
      </div>
      <div style={{fontSize: 13, color: '#6E6E73', textAlign: 'center', margin: '22px 10px 54px', lineHeight: 1.35, ...rise(prog(t, 0.8, 1.5), 24)}}>
        The accounts you add are your own muse.ai accounts. This app does not create new accounts.
      </div>
      <HomeIndicator />
    </div>
  </Screen>
);
