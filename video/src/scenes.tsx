import React from 'react';
import {palette} from './theme';
import {Welcome} from './screens/Welcome';
import {AccountsScene} from './screens/Accounts';
import {SwitchScene} from './screens/Switch';
import {HandoffScene} from './screens/Handoff';
import {MergeScene} from './screens/Merge';
import {ApprovalsScene} from './screens/Approvals';
import {WidgetScene} from './screens/Widget';
import {ThreadList} from './screens/Threads';

export type Pose = {ry: number; rx: number; rz: number};

export type SceneMeta = {
  kicker: string;
  title: string;
  body: string;
  chips?: string[];
  accent: string;
  pose: Pose;
  big?: boolean;
  render: (t: number) => React.ReactNode;
};

export const sceneMeta: SceneMeta[] = [
  {
    kicker: 'MusePool for iOS',
    title: 'One app. All your muse.ai accounts.',
    body: 'A native Swift app for iPhone and iPad. Add every muse.ai account you own and switch between them in two taps, with no logging out.',
    chips: ['iPhone & iPad', 'iOS 17+', 'SwiftUI', 'Open source'],
    accent: palette[0],
    pose: {ry: -24, rx: 7, rz: -2},
    render: (t) => <Welcome t={t} />,
  },
  {
    kicker: 'Accounts',
    title: 'Sign in once per account.',
    body: 'Each account lives in its own isolated WebKit data store with its own Keychain item. Cookies, sessions and history never mix.',
    chips: ['Isolated per account', 'Face ID', 'Paste cookies'],
    accent: palette[1],
    pose: {ry: -10, rx: 4, rz: 0},
    render: (t) => <AccountsScene t={t} />,
  },
  {
    kicker: 'Switching',
    title: 'Two taps. No login dance.',
    body: 'Long-press the avatar, tap an account. Warm accounts appear in under 300 ms; the header, badge and toast follow the colour of the account.',
    chips: ['Long-press to switch', 'Swipe the header', '< 300 ms'],
    accent: palette[1],
    pose: {ry: 14, rx: 3, rz: 1},
    render: (t) => <SwitchScene t={t} />,
  },
  {
    kicker: 'Hand-over',
    title: 'Switch mid-chat. Keep the thread.',
    body: 'The new account receives the part of the transcript it has not seen, then answers in context. One muse.ai session per account, tracked per thread.',
    chips: ['Context hand-over', 'Confirm first', 'Muara-compatible'],
    accent: palette[1],
    pose: {ry: -16, rx: 5, rz: -1},
    render: (t) => <HandoffScene t={t} />,
  },
  {
    kicker: 'Merge mode',
    title: 'Automatic failover.',
    body: 'A healthy account is picked for you, by priority or round robin. A failure before the send is redirected with a note; after the send, never.',
    chips: ['Priority / round robin', 'Cooldowns', 'Never twice'],
    accent: palette[2],
    pose: {ry: 18, rx: 4, rz: 1},
    render: (t) => <MergeScene t={t} />,
  },
  {
    kicker: 'Approvals & health',
    title: 'One list for every approval.',
    body: 'Permission requests from all accounts, labelled by account. Expired sessions get a red badge and a one-tap re-login for that account only.',
    chips: ['Cross-account approvals', 'Session check', 'Re-login in place'],
    accent: palette[3],
    pose: {ry: -8, rx: 6, rz: 0},
    render: (t) => <ApprovalsScene t={t} />,
  },
  {
    kicker: 'Everywhere',
    title: 'Widget, Shortcuts, Face ID.',
    body: 'Switch from the Home Screen widget or ask Siri. Lock the whole pool behind Face ID or your passcode.',
    chips: ['Home Screen widget', 'Siri Shortcuts', 'App lock'],
    accent: palette[4],
    pose: {ry: 12, rx: 8, rz: 1},
    render: (t) => <WidgetScene t={t} />,
  },
  {
    kicker: 'github.com/chanurholis/muse-multi-ios',
    title: 'MusePool',
    body: 'Open source · Swift · iOS 17+ · iPhone and iPad · built for personal use.',
    accent: palette[0],
    pose: {ry: -26, rx: 6, rz: -2},
    big: true,
    render: (t) => <ThreadList t={t} />,
  },
];
