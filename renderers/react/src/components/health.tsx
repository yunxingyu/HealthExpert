/**
 * The health components, drawn for the A2UI SDK.
 *
 * Each is a React view handed to `@a2ui/react`'s `createComponentImplementation`,
 * so it receives props the SDK's generic binder has already resolved: bound
 * values are values, `action` is a function to call, and a bound field has a
 * setter beside it. Nothing here reads a data model, follows a pointer or
 * evaluates a function — that is `@a2ui/web_core`'s job, and this package does
 * not do it a second time.
 *
 * What is left is the part only a health app can do: decide what a metric
 * card, a progress ring, a sleep summary and a piece of advice look like —
 * and how they move when the record behind them changes.
 */

import {useEffect, useId, useRef, useState, type CSSProperties, type ReactNode} from 'react';

import {ariaFrom} from '../accessibility.js';

// The binder's prop types are inferred from schemas loaded at runtime, so they
// are `any` by construction. Reading them through these helpers keeps the
// coercion in one place.
type Props = Record<string, any>; // eslint-disable-line @typescript-eslint/no-explicit-any
type BuildChild = (id: string, basePath?: string) => ReactNode;
export interface ViewProps {
  props: Props;
  buildChild: BuildChild;
}

const text = (value: unknown): string =>
  value === null || value === undefined ? '' : String(value);

/** A field that has not arrived: the binder resolves an unfilled binding to `undefined`. */
const isPending = (value: unknown) => value === undefined;

/**
 * A value the host has not sent yet, or an absent one, as the card's face.
 *
 * A dash for a metric that is on its way or unknown — an empty card reads as a
 * broken one. The dash is `aria-hidden`, so a screen reader hears nothing
 * rather than "dash".
 */
function Field({value}: {value: unknown}) {
  const shown = isPending(value) ? '—' : text(value);
  return <span className="he-field">{shown}</span>;
}

function aria(props: Props, role?: string) {
  return {...(role ? {role} : {}), ...ariaFrom(props['accessibility'])};
}

/* --------------------------------------------------------------------------
 * Motion
 * -------------------------------------------------------------------------- */

/** True when the person asked the system to keep motion down. */
function prefersReducedMotion(): boolean {
  if (typeof window === 'undefined' || typeof window.matchMedia !== 'function') return false;
  return window.matchMedia('(prefers-reduced-motion: reduce)').matches;
}

const easeOutCubic = (t: number) => 1 - Math.pow(1 - t, 3);

/**
 * A number that eases to its target instead of jumping there.
 *
 * The first paint shows the real value — a card is never caught at zero — and
 * every later change (a logged step count, a goal target) rolls from wherever
 * the last animation left off to the new one. Reduced motion gets the final
 * value on the first frame.
 */
function useAnimatedNumber(target: number | null, duration = 850): {value: number | null; done: boolean} {
  const [state, setState] = useState<{value: number | null; done: boolean}>(() => ({
    value: target,
    done: true,
  }));
  const fromRef = useRef<number>(target ?? 0);

  useEffect(() => {
    if (target === null || !Number.isFinite(target)) {
      fromRef.current = 0;
      setState({value: target, done: true});
      return;
    }
    if (prefersReducedMotion()) {
      fromRef.current = target;
      setState({value: target, done: true});
      return;
    }
    const from = Number.isFinite(fromRef.current) ? fromRef.current : 0;
    if (Math.abs(from - target) < 0.0001) {
      fromRef.current = target;
      setState({value: target, done: true});
      return;
    }
    let frame = 0;
    const start = performance.now();
    const tick = (now: number) => {
      const t = Math.min(1, (now - start) / duration);
      const value = from + (target - from) * easeOutCubic(t);
      fromRef.current = value;
      if (t < 1) {
        setState({value, done: false});
        frame = requestAnimationFrame(tick);
      } else {
        fromRef.current = target;
        setState({value: target, done: true});
      }
    };
    frame = requestAnimationFrame(tick);
    return () => cancelAnimationFrame(frame);
  }, [target, duration]);

  return state;
}

interface ParsedNumber {
  value: number;
  decimals: number;
  grouped: boolean;
}

/** A display string that is purely a number (optionally signed or grouped). */
function parseNumeric(source: string): ParsedNumber | null {
  const trimmed = source.trim();
  const match = /^([+-]?)(\d[\d,]*(?:\.\d+)?)$/.exec(trimmed);
  if (!match) return null;
  const digits = match[2]!.replace(/,/g, '');
  const value = Number((match[1] === '-' ? '-' : '') + digits);
  if (!Number.isFinite(value)) return null;
  const decimals = digits.includes('.') ? digits.split('.')[1]!.length : 0;
  return {value, decimals, grouped: match[2]!.includes(',')};
}

function formatNumber(value: number, decimals: number, grouped: boolean): string {
  const fixed = Math.abs(value).toFixed(decimals);
  if (!grouped) return (value < 0 ? '-' : '') + fixed;
  const [whole, fraction] = fixed.split('.');
  const separated = whole!.replace(/\B(?=(\d{3})+(?!\d))/g, ',');
  return (value < 0 ? '-' : '') + separated + (fraction ? `.${fraction}` : '');
}

/**
 * A numeric display value that counts up, then settles on the exact string the
 * host sent (so a decimal or a grouped number never gets reformatted away).
 */
function CountUp({value, className}: {value: unknown; className?: string}) {
  const target = isPending(value) ? null : parseNumeric(text(value));
  const animated = useAnimatedNumber(target ? target.value : null);
  const shown =
    !target || isPending(value)
      ? isPending(value)
        ? '—'
        : text(value)
      : animated.done || animated.value === null
        ? text(value)
        : formatNumber(animated.value, target.decimals, target.grouped);
  return <span className={className}>{shown}</span>;
}

/* --------------------------------------------------------------------------
 * Icons
 * -------------------------------------------------------------------------- */

type IconName =
  | 'steps'
  | 'sleep'
  | 'heart'
  | 'water'
  | 'food'
  | 'leaf'
  | 'arrowUp'
  | 'arrowDown'
  | 'check'
  | 'clock'
  | 'sparkle';

const ICON_PATHS: Record<IconName, ReactNode> = {
  steps: (
    <>
      <path d="M5 15.5v-2.2C5 11.4 4 10.5 4 8.3 4.1 5.6 5.4 2.5 8.2 2.5c1.9 0 2.5 1.8 2.5 3.4 0 3-1.9 5.3-1.9 8.2v1.4a1.9 1.9 0 0 1-3.8 0Z" />
      <path d="M19 21v-2.2c0-2 1-2.9 1-5.1-.1-2.7-1.4-5.8-4.2-5.8-1.9 0-2.5 1.8-2.5 3.4 0 3 1.9 5.3 1.9 8.2V21a1.9 1.9 0 0 0 3.8 0Z" />
      <path d="M4.8 12.6h3" />
      <path d="M16.2 17.6h3" />
    </>
  ),
  sleep: <path d="M20.8 13.2A8.5 8.5 0 1 1 10.8 3.2a6.8 6.8 0 0 0 10 10Z" />,
  heart: (
    <path d="M20.8 4.6a5.5 5.5 0 0 0-7.8 0L12 5.7l-1.1-1.1a5.5 5.5 0 0 0-7.8 7.8l1.1 1.1L12 21.2l7.8-7.7 1-1.1a5.5 5.5 0 0 0 0-7.8Z" />
  ),
  water: <path d="M12 2.7 17.7 8.3a8 8 0 1 1-11.4 0L12 2.7Z" />,
  food: (
    <>
      <path d="M3.8 11.5h16.4a8.2 8.2 0 0 1-16.4 0Z" />
      <path d="M8 3.2v4" />
      <path d="M12 2.4v4.8" />
      <path d="M16 3.2v4" />
      <path d="M8.5 21h7" />
    </>
  ),
  leaf: (
    <>
      <path d="M11 20A7 7 0 0 1 9.8 6.1C15.5 5 17 4.5 19 2c1 2 2 4.2 2 8 0 5.5-4.8 10-10 10Z" />
      <path d="M2 21c0-3 1.9-5.4 5.1-6C9.5 14.5 12 13 13 12" />
    </>
  ),
  arrowUp: (
    <>
      <path d="M7 17 17 7" />
      <path d="M8 7h9v9" />
    </>
  ),
  arrowDown: (
    <>
      <path d="M7 7l10 10" />
      <path d="M17 8v9H8" />
    </>
  ),
  check: <path d="m4.5 12.5 5 5 10-11" />,
  clock: (
    <>
      <circle cx="12" cy="12" r="8.5" />
      <path d="M12 7.5V12l3 1.8" />
    </>
  ),
  sparkle: (
    <>
      <path d="M12 3.5 13.7 9l5.5 1.7-5.5 1.7L12 17.9l-1.7-5.5L4.8 10.7 10.3 9 12 3.5Z" />
      <path d="M19 16.5v3" />
      <path d="M17.5 18h3" />
    </>
  ),
};

function HealthIcon({name}: {name: IconName}) {
  return (
    <svg
      className="he-icon"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.8"
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden
      focusable={false}
    >
      {ICON_PATHS[name]}
    </svg>
  );
}

/* --------------------------------------------------------------------------
 * Domains
 * -------------------------------------------------------------------------- */

type MetricDomain = 'steps' | 'sleep' | 'heart' | 'water' | 'food' | 'general';

const METRIC_ICON: Record<MetricDomain, IconName> = {
  steps: 'steps',
  sleep: 'sleep',
  heart: 'heart',
  water: 'water',
  food: 'food',
  general: 'leaf',
};

/** Which colour and glyph a metric wears, read from the label the model wrote. */
function metricDomain(label: string): MetricDomain {
  if (/步|走|运动|活动|消耗/.test(label)) return 'steps';
  if (/睡/.test(label)) return 'sleep';
  if (/心/.test(label)) return 'heart';
  if (/水|饮/.test(label)) return 'water';
  if (/食|卡|热|蛋白|营养/.test(label)) return 'food';
  return 'general';
}

/* --------------------------------------------------------------------------
 * MetricCard
 * -------------------------------------------------------------------------- */

/**
 * One number that matters: label over value, unit beside it, an optional
 * change line under it, and a domain glyph that gives the card a personality
 * before a single digit is read.
 */
export function MetricCard({props}: ViewProps) {
  const label = text(props['label']);
  const domain = metricDomain(label);
  const delta = text(props['delta']);
  const hasDelta = !isPending(props['delta']) && delta.length > 0;
  const trend = /^[+＋↑]/.test(delta.trim())
    ? 'up'
    : /^[-−↓]/.test(delta.trim())
      ? 'down'
      : 'flat';
  return (
    <div className={`he-metric he-domain-${domain}`} {...aria(props)}>
      <span className="he-metric-wash" aria-hidden />
      <div className="he-metric-top">
        <span className="he-metric-label">{label}</span>
        <span className="he-metric-icon" aria-hidden>
          <HealthIcon name={METRIC_ICON[domain]} />
        </span>
      </div>
      <span className="he-metric-value">
        <CountUp value={props['value']} />
        {text(props['unit']) && <span className="he-metric-unit">{text(props['unit'])}</span>}
      </span>
      {hasDelta && (
        <span className={`he-metric-delta is-${trend}`}>
          {trend !== 'flat' && (
            <HealthIcon name={trend === 'up' ? 'arrowUp' : 'arrowDown'} />
          )}
          {delta}
        </span>
      )}
    </div>
  );
}

/* --------------------------------------------------------------------------
 * GoalProgress
 * -------------------------------------------------------------------------- */

const RING_RADIUS = 28;
const RING_CIRCUMFERENCE = 2 * Math.PI * RING_RADIUS;

/** A goal as a ring and numbers: current against target, with how far is left. */
export function GoalProgress({props}: ViewProps) {
  const label = text(props['label']);
  const unit = text(props['unit']);
  const domain = metricDomain(label);
  const currentRaw = Number(props['current'] ?? 0);
  const targetRaw = Number(props['target'] ?? 0);
  const targetPending = isPending(props['target']);
  const hasTarget = !targetPending && Number.isFinite(targetRaw) && targetRaw > 0;
  const ratio = hasTarget ? Math.min(1, Math.max(0, (Number.isFinite(currentRaw) ? currentRaw : 0) / targetRaw)) : 0;
  const targetPct = hasTarget ? ratio * 100 : null;
  const animated = useAnimatedNumber(targetPct, 900);
  const shownPct = Math.max(0, Math.min(100, animated.value ?? 0));
  const shownRatio = shownPct / 100;
  const complete = hasTarget && ratio >= 1;
  const gradientId = `he-ring-${useId().replace(/[^a-zA-Z0-9_-]/g, '')}`;

  const currentOk = !isPending(props['current']) && Number.isFinite(currentRaw);
  const remaining =
    hasTarget && currentOk ? Math.max(0, targetRaw - currentRaw) : null;
  const remainingText =
    remaining === null
      ? ''
      : Number.isInteger(remaining)
        ? String(remaining)
        : remaining.toFixed(1);

  const hint = complete
    ? '今日目标已达成，保持这个节奏'
    : remaining !== null
      ? `还差 ${remainingText}${unit ? ` ${unit}` : ''}`
      : hasTarget
        ? '等待记录当前进度'
        : '设定目标后自动计算进度';

  const ariaValues = {
    'aria-valuemin': 0,
    'aria-valuemax': hasTarget ? targetRaw : undefined,
    'aria-valuenow': currentOk ? currentRaw : undefined,
  };

  return (
    <div
      className={`he-goal he-domain-${domain}${complete ? ' is-complete' : ''}`}
      {...aria(props, 'progressbar')}
      {...ariaValues}
    >
      <div className="he-goal-ring-wrap" aria-hidden>
        <svg className="he-goal-ring" viewBox="0 0 72 72">
          <defs>
            <linearGradient id={gradientId} x1="0" y1="0" x2="1" y2="1">
              <stop offset="0%" stopColor="var(--he-hue)" />
              <stop offset="100%" stopColor="var(--he-hue-bright, var(--he-accent-strong))" />
            </linearGradient>
          </defs>
          <circle className="he-goal-ring-track" cx="36" cy="36" r={RING_RADIUS} />
          <circle
            className="he-goal-ring-fill"
            cx="36"
            cy="36"
            r={RING_RADIUS}
            stroke={`url(#${gradientId})`}
            strokeDasharray={RING_CIRCUMFERENCE}
            strokeDashoffset={RING_CIRCUMFERENCE * (1 - shownRatio)}
          />
        </svg>
        <span className="he-goal-ring-label">
          {targetPct === null ? '—' : `${Math.round(shownPct)}%`}
        </span>
      </div>
      <div className="he-goal-body">
        <div className="he-goal-head">
          <span className="he-goal-label">{label}</span>
          <span className={`he-goal-badge${complete ? ' is-done' : ''}`}>
            {complete && <HealthIcon name="check" />}
            {complete ? '已达成' : hasTarget ? '进行中' : '未设目标'}
          </span>
        </div>
        <span className="he-goal-numbers">
          <Field value={props['current']} />
          {' / '}
          <Field value={props['target']} />
          {unit && <span className="he-goal-unit">{unit}</span>}
        </span>
        <div className="he-goal-track" aria-hidden>
          <div
            className="he-goal-fill"
            style={{'--he-goal-ratio': shownRatio} as CSSProperties}
          />
        </div>
        <span className="he-goal-hint">{hint}</span>
      </div>
    </div>
  );
}

/* --------------------------------------------------------------------------
 * AdviceCard
 * -------------------------------------------------------------------------- */

/** One piece of advice: a domain glyph, its tag, a title and the body. */
export function AdviceCard({props}: ViewProps) {
  const tag = text(props['tag']);
  const domain = tagClass(tag);
  return (
    <div className={`he-advice he-advice-${domain} he-domain-${domain}`} {...aria(props)}>
      <span className="he-advice-orb" aria-hidden />
      <span className="he-advice-icon" aria-hidden>
        <HealthIcon name={iconFor(tag)} />
      </span>
      <div className="he-advice-body">
        <div className="he-advice-head">
          <span className="he-advice-title">{text(props['title'])}</span>
          {tag && <span className="he-advice-tag">{tag}</span>}
        </div>
        <span className="he-advice-text">{text(props['body'])}</span>
      </div>
    </div>
  );
}

/* --------------------------------------------------------------------------
 * SleepSummary
 * -------------------------------------------------------------------------- */

const STARS: {x: number; y: number; size: number; delay: number}[] = [
  {x: 56, y: 18, size: 2, delay: 0},
  {x: 72, y: 30, size: 1.5, delay: 0.8},
  {x: 86, y: 16, size: 2.2, delay: 1.6},
  {x: 44, y: 40, size: 1.4, delay: 2.1},
  {x: 92, y: 48, size: 1.5, delay: 1.1},
  {x: 64, y: 62, size: 1.8, delay: 2.6},
  {x: 80, y: 76, size: 1.3, delay: 0.4},
  {x: 30, y: 62, size: 1.5, delay: 1.9},
];

/** Last night, on one night-sky card: when, how long, how good. */
export function SleepSummary({props}: ViewProps) {
  const quality = text(props['quality']);
  const known = quality === 'good' || quality === 'fair' || quality === 'poor';
  const qualityLabel =
    quality === 'good' ? '睡得好' : quality === 'fair' ? '一般' : quality === 'poor' ? '睡得差' : '';
  const duration = text(props['duration']);
  const hasDuration = !isPending(props['duration']) && duration.length > 0;
  return (
    <div
      className={`he-sleep${known ? ` he-sleep-${quality}` : ''}`}
      {...aria(props)}
    >
      <div className="he-sleep-sky" aria-hidden>
        <span className="he-sleep-moon">
          <svg viewBox="0 0 24 24" fill="currentColor" focusable={false}>
            <path d="M20.8 13.2A8.5 8.5 0 1 1 10.8 3.2a6.8 6.8 0 0 0 10 10Z" />
          </svg>
        </span>
        {STARS.map((star, index) => (
          <span
            key={index}
            className="he-sleep-star"
            style={{
              left: `${star.x}%`,
              top: `${star.y}%`,
              width: star.size,
              height: star.size,
              animationDelay: `${star.delay}s`,
            }}
          />
        ))}
        <svg className="he-sleep-horizon" viewBox="0 0 320 80" preserveAspectRatio="none">
          <path d="M0 70 C 60 30, 110 26, 160 48 S 260 74, 320 34" />
        </svg>
      </div>
      <div className="he-sleep-top">
        <span className="he-sleep-kicker">昨晚睡眠</span>
        {qualityLabel && <span className={`he-sleep-quality he-quality-${quality}`}>{qualityLabel}</span>}
      </div>
      <div className="he-sleep-times">
        <span className="he-sleep-time">
          <span className="he-sleep-time-cap">入睡</span>
          <Field value={props['bedtime']} />
        </span>
        <span className="he-sleep-arrow" aria-hidden>
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" focusable={false}>
            <path d="M4 12h15" />
            <path d="m13 6 6 6-6 6" />
          </svg>
        </span>
        <span className="he-sleep-time">
          <span className="he-sleep-time-cap">醒来</span>
          <Field value={props['wakeup']} />
        </span>
      </div>
      <span className="he-sleep-row">
        {hasDuration && (
          <span className="he-sleep-duration">
            <HealthIcon name="clock" />
            {duration} 小时
          </span>
        )}
      </span>
    </div>
  );
}

/** The glyph per advice domain. */
function iconFor(tag: string): IconName {
  switch (tag) {
    case '运动':
      return 'steps';
    case '睡眠':
      return 'sleep';
    case '饮食':
      return 'food';
    case '饮水':
      return 'water';
    default:
      return 'heart';
  }
}

function tagClass(tag: string): string {
  switch (tag) {
    case '运动':
      return 'exercise';
    case '睡眠':
      return 'sleep';
    case '饮食':
      return 'food';
    case '饮水':
      return 'water';
    default:
      return 'general';
  }
}

/** Every component the health catalog draws itself, by name. */
export const HEALTH_VIEWS: Record<
  string,
  (view: ViewProps) => ReactNode
> = {
  MetricCard,
  GoalProgress,
  AdviceCard,
  SleepSummary,
};
