/**
 * The HealthExpert mark: a heartbeat in a rounded green tile.
 *
 * Its gradient and the tracing heartbeat are what make the brand feel alive
 * in the header, the key gate and the empty conversation.
 */

import {useId} from 'react';

export function BrandMark({size = 26}: {size?: number}) {
  const gradient = `he-brand-${useId().replace(/[^a-zA-Z0-9_-]/g, '')}`;
  return (
    <svg
      className="he-brand-svg"
      viewBox="0 0 32 32"
      width={size}
      height={size}
      aria-hidden
      focusable="false"
    >
      <defs>
        <linearGradient id={gradient} x1="0" y1="0" x2="1" y2="1">
          <stop offset="0%" stopColor="#3ccb93" />
          <stop offset="55%" stopColor="#1e9a67" />
          <stop offset="100%" stopColor="#0f7451" />
        </linearGradient>
      </defs>
      <rect width="32" height="32" rx="10" fill={`url(#${gradient})`} />
      <path
        className="he-brand-pulse"
        d="M5.5 16.5h4.3l2.8-7.6 5.1 15 2.9-7.4h5.9"
        fill="none"
        stroke="#ffffff"
        strokeWidth="2.3"
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </svg>
  );
}
