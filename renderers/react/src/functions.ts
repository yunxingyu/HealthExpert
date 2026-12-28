/**
 * The one function the health catalog adds, evaluated in the renderer.
 *
 * Declared in `catalogs/a2ui-health/catalog.json` in the v1.0 shape (`@call`,
 * a top-level `returnType`), and pure: the SDK resolves its arguments
 * (bindings, nested calls) before calling it, and re-evaluates when the data
 * it reads changes.
 */

type Args = Record<string, unknown>;

/** Whether two values are the same, compared as text; for marking a row chosen. */
export function equals(args: Args): boolean {
  const a = args['a'];
  const b = args['b'];
  if (a === undefined || a === null || a === '' || b === undefined || b === null || b === '')
    return false;
  return String(a) === String(b);
}
