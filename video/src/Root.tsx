import React from 'react';
import {Composition} from 'remotion';
import {Demo} from './Demo';
import {FPS, HEIGHT, WIDTH, totalFrames} from './timeline';

export const Root: React.FC = () => (
  <Composition id="MusePoolDemo" component={Demo} durationInFrames={totalFrames} fps={FPS} width={WIDTH} height={HEIGHT} />
);
