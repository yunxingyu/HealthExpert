/**
 * The standing home panel: the record of the conversation, kept current by
 * the server through `updateDataModel` alone.
 */

import type {Surfaces} from '../surfaces.js';
import {SurfaceView} from './SurfaceView.js';

function todayLabel(): string {
  try {
    const now = new Date();
    const date = new Intl.DateTimeFormat('zh-CN', {month: 'long', day: 'numeric'}).format(now);
    const weekday = new Intl.DateTimeFormat('zh-CN', {weekday: 'short'}).format(now);
    return `${date} · ${weekday}`;
  } catch {
    return '';
  }
}

export function HomePanel({surfaces, hasHome}: {surfaces: Surfaces; hasHome: boolean}) {
  return (
    <div className="he-home">
      <div className="he-home-head">
        <span className="he-home-date">{todayLabel()}</span>
        <span className="he-home-live">
          <span className="he-pulse-dot" aria-hidden />
          实时同步
        </span>
      </div>
      <h2 className={hasHome ? 'he-sr-only' : 'he-home-title'}>今日概览</h2>
      {hasHome ? (
        <div className="he-home-body">
          <SurfaceView surfaces={surfaces} surfaceId="home" />
        </div>
      ) : (
        <div className="he-home-empty">
          <div className="he-empty-orb" aria-hidden>
            <span className="he-empty-ring he-empty-ring-1" />
            <span className="he-empty-ring he-empty-ring-2" />
            <span className="he-empty-core">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" focusable="false">
                <path d="M3 12h4l2.5-6.5 5 13L17 12h4" />
              </svg>
            </span>
          </div>
          <p className="he-home-empty-title">今天还没有记录</p>
          <p className="he-home-empty-text">
            告诉我今天的步数或昨晚的睡眠，你的健康面板就会长出来。
          </p>
          <div className="he-home-chips" aria-hidden>
            <span>步数</span>
            <span>睡眠</span>
            <span>心率</span>
            <span>饮水</span>
          </div>
        </div>
      )}
    </div>
  );
}
