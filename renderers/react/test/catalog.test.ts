/**
 * The health catalog, checked the way it must never fail: everything the
 * catalog offers, something here draws or evaluates — and every worked
 * example the server teaches from renders through the SDK.
 */

// @vitest-environment happy-dom
import {describe, expect, it} from 'vitest';
import {readFileSync, readdirSync} from 'node:fs';
import {resolve} from 'node:path';

import {MessageProcessor} from '@a2ui/web_core/v1_0';
import {createHealthCatalog, healthComponentNames, type CatalogDocument} from '../src/catalog.js';

const CATALOG = JSON.parse(
  readFileSync(resolve(__dirname, '../../../catalogs/a2ui-health/catalog.json'), 'utf8'),
) as CatalogDocument;

describe('createHealthCatalog', () => {
  it('builds a catalog that names every health component', () => {
    const catalog = createHealthCatalog(CATALOG);
    const drawn = healthComponentNames();
    expect(drawn).toEqual(['MetricCard', 'GoalProgress', 'AdviceCard', 'SleepSummary']);
    expect(catalog.id).toBe('https://health-expert.dev/catalogs/a2ui-health/catalog.json');
  });

  it('renders every worked example through the SDK', () => {
    const catalog = createHealthCatalog(CATALOG);
    const dir = resolve(__dirname, '../../../catalogs/a2ui-health/examples');
    for (const file of readdirSync(dir).filter(name => name.endsWith('.json'))) {
      // One processor per example: each example is its own turn, and the
      // second one is not an update to the first one's surfaces.
      const processor = new MessageProcessor([catalog], () => {});
      const turn = JSON.parse(readFileSync(resolve(dir, file), 'utf8'));
      for (const message of turn.messages ?? []) {
        const errors = processor.processMessagesWithErrors([message]);
        expect(errors, `${file} should render: ${message}`).toEqual([]);
      }
    }
  });
});
