// Mirrors MusePool/App/Theme.swift and MusePoolCore/Account.swift so the mock looks like the app.
export const palette = ['#0A84FF', '#30D158', '#FF9F0A', '#FF375F', '#BF5AF2', '#64D2FF', '#FF453A', '#5E5CE6'];

export type State = 'online' | 'auth' | 'cooldown' | 'offline' | 'new' | 'error';

export const stateInfo: Record<State, {label: string; color: string}> = {
  online: {label: 'Online', color: '#30D158'},
  auth: {label: 'Login needed', color: '#FF453A'},
  cooldown: {label: 'Cooldown', color: '#FF9F0A'},
  offline: {label: 'Offline', color: '#8E8E93'},
  new: {label: 'Not logged in', color: '#8E8E93'},
  error: {label: 'Error', color: '#FF453A'},
};

export type Acc = {id: string; label: string; color: number; state: State; initials: string; used: string};

export const accounts: Acc[] = [
  {id: 'personal', label: 'Personal', color: 0, state: 'online', initials: 'P', used: '2 min ago'},
  {id: 'work', label: 'Work', color: 1, state: 'online', initials: 'W', used: '1 hr ago'},
  {id: 'trial', label: 'Trial', color: 2, state: 'auth', initials: 'T', used: 'yesterday'},
  {id: 'team', label: 'Editorial team', color: 4, state: 'online', initials: 'ET', used: '3 days ago'},
];

export const byId = (id: string): Acc => accounts.find((a) => a.id === id)!;

export const hexA = (hex: string, alpha: number): string => {
  const n = parseInt(hex.slice(1), 16);
  return `rgba(${(n >> 16) & 255}, ${(n >> 8) & 255}, ${n & 255}, ${alpha})`;
};

/** Opaque blend of `hex` at `alpha` over the grouped background (#F2F2F7), for layers that crossfade. */
export const blend = (hex: string, alpha: number, base = '#F2F2F7'): string => {
  const n = parseInt(hex.slice(1), 16);
  const b = parseInt(base.slice(1), 16);
  const ch = (shift: number) => Math.round(alpha * ((n >> shift) & 255) + (1 - alpha) * ((b >> shift) & 255));
  return `rgb(${ch(16)}, ${ch(8)}, ${ch(0)})`;
};

export const font =
  '-apple-system, BlinkMacSystemFont, "SF Pro Text", "SF Pro Display", "Helvetica Neue", Helvetica, Arial, sans-serif';
