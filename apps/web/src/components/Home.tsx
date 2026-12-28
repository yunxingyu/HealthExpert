/**
 * The standing home panel: the record of the conversation, kept current by
 * the server through `updateDataModel` alone.
 */

import type {Surfaces} from '../surfaces.js';
import {SurfaceView} from './SurfaceView.js';

export function HomePanel({surfaces, hasHome}: {surfaces: Surfaces; hasHome: boolean}) {
  return (
    <div className="he-home">
      <h2 className="he-home-title">今日概览</h2>
      {hasHome ? (
        <SurfaceView surfaces={surfaces} surfaceId="home" />
      ) : (
        <p className="he-home-empty">还没有数据。告诉我今天的步数或昨晚的睡眠，面板就会长出来。</p>
      )}
    </div>
  );
}
