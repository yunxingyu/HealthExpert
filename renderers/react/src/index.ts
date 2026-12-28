/**
 * The health catalog for the A2UI SDK renderers.
 *
 * Render with `@a2ui/web_core`'s `MessageProcessor` and `@a2ui/react`'s
 * `A2uiSurface`; this package supplies only what is health: the catalog
 * (`createHealthCatalog`), its client-side function, Markdown for `Text`, and
 * the stylesheet that themes the SDK's basic components and draws ours.
 */

export {createHealthCatalog, healthComponentNames, type CatalogDocument} from './catalog.js';
export {equals} from './functions.js';
export {renderMarkdown} from './markdown.js';
export {ariaFrom, type AriaAttributes} from './accessibility.js';
