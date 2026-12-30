/**
 * The Catalog view: every component in the catalog, and every worked example
 * rendered live through the SDK — no model in the path.
 */

import {useEffect, useMemo, useState, type CSSProperties} from 'react';
import {MessageProcessor, type ProcessableMessage} from '@a2ui/web_core/v1_0';
import {A2uiSurface, MarkdownContext} from '@a2ui/react';
import type {ReactCatalogComponent} from '@a2ui/react';
import {renderMarkdown} from '@health-expert/renderer';
import {healthCatalog} from '../surfaces.js';
import {express} from '../api.js';

import catalogDocument from '../../../../catalogs/a2ui-health/catalog.json';
import exampleLogSteps from '../../../../catalogs/a2ui-health/examples/10-log-steps.json';
import exampleSleep from '../../../../catalogs/a2ui-health/examples/20-sleep-report.json';
import exampleGoals from '../../../../catalogs/a2ui-health/examples/30-goal-progress.json';
import exampleHome from '../../../../catalogs/a2ui-health/examples/40-home-overview.json';

type Json = Record<string, unknown>;

const EXAMPLES: {name: string; hint: string; messages: ProcessableMessage[]}[] = [
  {name: '记步数', hint: '指标卡 + 快动作按钮', messages: exampleLogSteps.messages as ProcessableMessage[]},
  {name: '睡眠报告', hint: '夜空睡眠卡', messages: exampleSleep.messages as ProcessableMessage[]},
  {name: '目标进度', hint: '环形进度与剩余量', messages: exampleGoals.messages as ProcessableMessage[]},
  {name: '首页概览', hint: '今日面板完整布局', messages: exampleHome.messages as ProcessableMessage[]},
];

export function CatalogView() {
  const document = catalogDocument as Json;
  const components = document['components'] as Json;
  const names = Object.keys(components);
  const [showExpress, setShowExpress] = useState<string>('');

  return (
    <div className="he-catalog">
      <header className="he-catalog-head">
        <span className="he-catalog-eyebrow">A2UI 1.0 · Live catalog</span>
        <h1>组件目录</h1>
        <p>
          {names.length} 个组件，模型从中选、渲染器照着画——与服务器编译的是同一份
          catalog.json。下面的示例全部经过 SDK 渲染，不经过模型。
        </p>
        <div className="he-catalog-stats">
          <span>
            <strong>{names.length}</strong> 个组件
          </span>
          <span>
            <strong>{EXAMPLES.length}</strong> 个工作示例
          </span>
          <span className="he-catalog-live">
            <i aria-hidden />
            实时渲染
          </span>
        </div>
      </header>

      <section className="he-catalog-section">
        <h2>工作示例</h2>
        <div className="he-examples">
          {EXAMPLES.map((example, index) => (
            <ExampleCard
              key={example.name}
              index={index}
              name={example.name}
              hint={example.hint}
              messages={example.messages}
              onExpress={() => {
                express(example.messages)
                  .then(setShowExpress)
                  .catch(error => setShowExpress(String(error)));
              }}
            />
          ))}
        </div>
        {showExpress && (
          <details className="he-express" open>
            <summary>示例的 Express 源码（服务器解编译）</summary>
            <pre>{showExpress}</pre>
          </details>
        )}
      </section>

      <section className="he-catalog-section">
        <h2>组件清单</h2>
        <ul className="he-component-list">
          {names.map(name => (
            <li key={name} className="he-component-row">
              <span className="he-component-name">{name}</span>
              <span className="he-component-required">
                必填:{' '}
                {((components[name] as Json)['required'] as string[] | undefined)?.join(', ') ||
                  '—'}
              </span>
            </li>
          ))}
        </ul>
      </section>
    </div>
  );
}

/** One worked example, applied to a fresh processor and rendered live. */
function ExampleCard({
  index,
  name,
  hint,
  messages,
  onExpress,
}: {
  index: number;
  name: string;
  hint: string;
  messages: ProcessableMessage[];
  onExpress: () => void;
}) {
  const processor = useMemo(
    () =>
      new MessageProcessor<ReactCatalogComponent>([healthCatalog()], () => {}, {
        errorHandler: error => console.warn('[catalog] rejected:', error.error.message),
      }),
    [],
  );
  const [, setVersion] = useState(0);

  useEffect(() => {
    processor.onSurfaceCreated(() => setVersion(v => v + 1));
    processor.onSurfaceDeleted(() => setVersion(v => v + 1));
    for (const message of messages) processor.processMessages([message]);
    return () => {
      processor.onSurfaceCreated(() => {});
      processor.onSurfaceDeleted(() => {});
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const surfaceId = messages.length
    ? (messages[0] as Json | undefined) &&
      ((messages[0] as Json)['createSurface'] as Json | undefined)?.['surfaceId']
    : undefined;

  // The surface exists only after the messages are applied (in the effect
  // below, which bumps `version`); the first render draws nothing.
  const surface = typeof surfaceId === 'string' ? processor.getSurface(surfaceId) : undefined;

  return (
    <div
      className="he-example"
      style={{'--he-delay': `${index * 70}ms`} as CSSProperties}
    >
      <div className="he-example-head">
        <div className="he-example-title">
          <span className="he-example-index" aria-hidden>
            {String(index + 1).padStart(2, '0')}
          </span>
          <div>
            <h3>{name}</h3>
            <small>{hint}</small>
          </div>
        </div>
        <button className="he-example-express" onClick={onExpress}>
          Express 源码
        </button>
      </div>
      {surface && (
        <MarkdownContext.Provider value={renderMarkdown}>
          <div className="he-example-body a2-surface">
            <A2uiSurface surface={surface} />
          </div>
        </MarkdownContext.Provider>
      )}
    </div>
  );
}
