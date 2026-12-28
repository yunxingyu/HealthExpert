import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:health_expert_renderer/health_expert_renderer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every component and function in the catalog document resolves', () async {
    final String json = await rootBundle.loadString('assets/catalog.json');
    final Map<String, Object?> doc = jsonDecode(json) as Map<String, Object?>;
    final catalog = createHealthCatalog(jsonEncode(doc));
    for (final String name in (doc['components'] as Map).keys) {
      expect(catalog.components.containsKey(name), true, reason: name);
    }
    for (final String name in (doc['functions'] as Map).keys) {
      expect(catalog.functions.containsKey(name), true, reason: name);
    }
  });

  test('an uncovered component throws, naming it', () async {
    final String json = await rootBundle.loadString('assets/catalog.json');
    final Map<String, Object?> doc = jsonDecode(json) as Map<String, Object?>;
    final Map<String, Object?> defs = (doc[r'$defs'] as Map)
        .cast<String, Object?>();
    final Map<String, Object?> anyComponent = (defs['anyComponent'] as Map)
        .cast<String, Object?>();
    final Map<String, Object?> crafted = {
      ...doc,
      'components': {
        ...(doc['components'] as Map).cast<String, Object?>(),
        'Nope': {
          'type': 'object',
          'properties': {
            'component': {'const': 'Nope'},
          },
          'required': ['component'],
        },
      },
      r'$defs': {
        ...defs,
        'anyComponent': {
          ...anyComponent,
          'oneOf': [
            ...(anyComponent['oneOf'] as List),
            {r'$ref': '#/components/Nope'},
          ],
        },
      },
    };
    expect(
      () => createHealthCatalog(jsonEncode(crafted)),
      throwsA(predicate((e) => '$e'.contains('Nope'))),
    );
  });
}
