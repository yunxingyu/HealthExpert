import 'dart:convert';

import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:a2ui_flutter/basic_catalog.dart';
import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter/services.dart' show rootBundle;
import 'package:url_launcher/url_launcher.dart';

import 'components/health.dart';
import 'functions.dart';

/// The catalog a `MessageProcessor` renders the health app with.
///
/// It mirrors `renderers/react/src/catalog.ts`:
///
///   - the **schema** is the health catalog document
///     (`catalogs/a2ui-health/catalog.json`, the same one the server parses
///     the model's output with);
///   - the **basic components and functions** are the SDK's own v1.0
///     implementations, taken by name;
///   - the **health components** are this package's Flutter widgets, and the
///     one client-side function, `equals`, is [EqualsFunction].
///
/// Throws a [StateError] naming the entry when the document offers a
/// component or function nothing here can draw or evaluate, because a catalog
/// that offers the agent something the renderer cannot show is the one
/// mistake a catalog must not make.
CatalogImplementation createHealthCatalog(String catalogJson) {
  final Map<String, Object?> json =
      jsonDecode(catalogJson) as Map<String, Object?>;
  final CatalogApi document = Catalog.fromJson(json);

  final Map<String, ComponentImplementation> basicComponents = {
    for (final ComponentImplementation component in BasicComponents.all)
      component.name: component,
  };
  final Map<String, FunctionImplementation> basicFunctions =
      BasicCatalog.v1_0(locale: 'zh-CN', openUrl: launchUrl).functions;

  final components = <ComponentImplementation>[];
  for (final MapEntry<String, ComponentApi> entry
      in document.components.entries) {
    final String name = entry.key;
    final ComponentApi api = entry.value;
    final ComponentWidgetBuilder? builder =
        basicComponents[name]?.builder ?? healthViews[name];
    if (builder == null) {
      throw StateError('The catalog offers $name, and nothing here draws it.');
    }
    components.add(
      ComponentImplementation(
        name: name,
        schema: api.schema,
        allowedParents: api.allowedParents,
        allowedChildren: api.allowedChildren,
        builder: builder,
      ),
    );
  }

  final functions = <FunctionImplementation>[];
  for (final MapEntry<String, FunctionApi> entry
      in document.functions.entries) {
    final String name = entry.key;
    final FunctionApi api = entry.value;
    if (name == 'equals') {
      functions.add(EqualsFunction(api));
      continue;
    }
    final FunctionImplementation? fromSdk = basicFunctions[name];
    if (fromSdk == null) {
      throw StateError(
        'The catalog offers $name(), and nothing here evaluates it.',
      );
    }
    functions.add(_DocSchemaFunction(api, fromSdk));
  }

  return CatalogImplementation(
    id: document.id,
    components: components,
    functions: functions,
    schemaId: document.schemaId,
    title: document.title,
    description: document.description,
    protocolVersion: document.protocolVersion,
    instructions: document.instructions,
    definitions: document.definitions,
  );
}

/// The catalog document bundled with this package, as a ready catalog.
///
/// `cache: false` on purpose: `rootBundle` caches the Future of a cached
/// `loadString`, and awaiting that same Future from a second `testWidgets`
/// never completes (the Future belongs to the first test's fake-async zone).
///
/// A package asset is read under `packages/<package>/assets/...` from an app
/// that depends on this package; inside the package's own tests the plain
/// key is the one that exists.
Future<CatalogImplementation> loadHealthCatalogBundle() async {
  const String asset = 'assets/catalog.json';
  final String json;
  try {
    json = await rootBundle.loadString(
      'packages/health_expert_renderer/$asset',
      cache: false,
    );
  } on FlutterError {
    final String fallback = await rootBundle.loadString(asset, cache: false);
    return createHealthCatalog(fallback);
  }
  return createHealthCatalog(json);
}

/// An SDK basic function re-declared with the catalog document's signature,
/// delegating its call to the SDK's implementation.
class _DocSchemaFunction extends FunctionImplementation {
  _DocSchemaFunction(FunctionApi signature, this._impl)
    : super(
        name: signature.name,
        argumentSchema: signature.argumentSchema,
        returnType: signature.returnType,
        description: signature.description,
        allowedCallers: signature.declaredAllowedCallers,
        requiresUserActivation: signature.declaredRequiresUserActivation,
        definition: signature.definition,
      );

  final FunctionImplementation _impl;

  @override
  Object? execute(
    Map<String, dynamic> args,
    DataContext context, [
    CancellationSignal? cancellationSignal,
  ]) => _impl.execute(args, context, cancellationSignal);
}
