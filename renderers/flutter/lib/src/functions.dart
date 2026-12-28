import 'package:a2ui_core/a2ui_core.dart';

/// The one function the health catalog adds, evaluated in the renderer.
///
/// Declared in `catalogs/a2ui-health/catalog.json` and pure: the SDK
/// resolves its arguments (bindings, nested calls) before calling it, and
/// re-evaluates when the data it reads changes.
class EqualsFunction extends FunctionImplementation {
  /// Wraps the `equals` signature the catalog document declares.
  EqualsFunction(FunctionApi signature)
    : super(
        name: signature.name,
        argumentSchema: signature.argumentSchema,
        returnType: signature.returnType,
        description: signature.description,
        allowedCallers: signature.declaredAllowedCallers,
        requiresUserActivation: signature.declaredRequiresUserActivation,
        definition: signature.definition,
      );

  @override
  Object? execute(
    Map<String, dynamic> args,
    DataContext context, [
    CancellationSignal? cancellationSignal,
  ]) {
    final Object? a = args['a'];
    final Object? b = args['b'];
    if (a == null || a == '' || b == null || b == '') return false;
    return '$a' == '$b';
  }
}
