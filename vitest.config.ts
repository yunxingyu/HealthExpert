import {dirname, resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
import {defineConfig} from 'vitest/config';

const root = dirname(fileURLToPath(import.meta.url));

export default defineConfig({
  resolve: {
    alias: {
      // Test the source, not the last build of it.
      '@health-expert/renderer': resolve(root, 'renderers/react/src/index.ts'),
    },
  },
  test: {
    // `.tsx` as well as `.ts`, because a test that renders a component is
    // written in JSX like the component is.
    include: ['renderers/*/test/**/*.test.ts?(x)', 'apps/*/test/**/*.test.ts?(x)'],
    environment: 'node',
    testTimeout: 20_000,
  },
});
