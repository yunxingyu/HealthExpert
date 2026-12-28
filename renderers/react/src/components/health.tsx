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
 * card, a progress bar, a sleep summary and a piece of advice look like.
 */

import {type ReactNode} from 'react';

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

/**
 * One number that matters: label over value, unit beside it, an optional
 * change line under it.
 */
export function MetricCard({props}: ViewProps) {
  return (
    <div className="he-metric" {...aria(props)}>
      <span className="he-metric-label">{text(props['label'])}</span>
      <span className="he-metric-value">
        <Field value={props['value']} />
        {text(props['unit']) && <span className="he-metric-unit">{text(props['unit'])}</span>}
      </span>
      {!isPending(props['delta']) && text(props['delta']) && (
        <span className="he-metric-delta">{text(props['delta'])}</span>
      )}
    </div>
  );
}

/** A goal as a bar: current against target, with the numbers beside it. */
export function GoalProgress({props}: ViewProps) {
  const current = Number(props['current'] ?? 0);
  const target = Number(props['target'] ?? 0);
  const ratio = Number.isFinite(target) && target > 0 ? Math.min(1, current / target) : 0;
  return (
    <div className="he-goal" {...aria(props, 'progressbar')}>
      <div className="he-goal-head">
        <span className="he-goal-label">{text(props['label'])}</span>
        <span className="he-goal-numbers">
          <Field value={props['current']} />
          {' / '}
          <Field value={props['target']} />
          {text(props['unit']) && <span className="he-goal-unit">{text(props['unit'])}</span>}
        </span>
      </div>
      <div className="he-goal-track">
        <div className="he-goal-fill" style={{width: `${ratio * 100}%`}} />
      </div>
    </div>
  );
}

/** One piece of advice: a tag with its own colour, a title, the body. */
export function AdviceCard({props}: ViewProps) {
  const tag = text(props['tag']);
  return (
    <div className={`he-advice ${tag ? 'he-advice-' + tagClass(tag) : ''}`} {...aria(props)}>
      <span className="he-advice-icon" aria-hidden>
        {iconFor(tag)}
      </span>
      <div className="he-advice-body">
        <span className="he-advice-title">{text(props['title'])}</span>
        <span className="he-advice-text">{text(props['body'])}</span>
      </div>
    </div>
  );
}

/** Last night, on one card: when, how long, how good. */
export function SleepSummary({props}: ViewProps) {
  const quality = text(props['quality']);
  const qualityLabel =
    quality === 'good' ? '睡得好' : quality === 'fair' ? '一般' : quality === 'poor' ? '睡得差' : '';
  return (
    <div className="he-sleep" {...aria(props)}>
      <span className="he-sleep-times">
        <Field value={props['bedtime']} />
        {' → '}
        <Field value={props['wakeup']} />
      </span>
      <span className="he-sleep-row">
        {!isPending(props['duration']) && (
          <span className="he-sleep-duration">{text(props['duration'])} 小时</span>
        )}
        {qualityLabel && <span className={`he-sleep-quality he-quality-${quality}`}>{qualityLabel}</span>}
      </span>
    </div>
  );
}

/** The Material Icons ligature per advice domain, and the class per domain. */
function iconFor(tag: string): string {
  switch (tag) {
    case '运动':
      return 'directions_run';
    case '睡眠':
      return 'bedtime';
    case '饮食':
      return 'restaurant';
    case '饮水':
      return 'water_drop';
    default:
      return 'favorite';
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
