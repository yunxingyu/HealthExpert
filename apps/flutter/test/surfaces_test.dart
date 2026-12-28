import 'dart:convert';
import 'dart:io';

import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_expert_app/surfaces.dart';
import 'package:material_ui/material_ui.dart';

List<Object?> exampleMessages(String example) {
  final String file = File(
    '../../catalogs/a2ui-health/examples/$example',
  ).readAsStringSync();
  final Map<String, Object?> doc = jsonDecode(file) as Map<String, Object?>;
  return doc['messages'] as List<Object?>;
}

Widget wrap(Surfaces surfaces, String surfaceId) {
  final SurfaceModel<ComponentImplementation>? surface = surfaces.get(
    surfaceId,
  );
  return MaterialApp(home: Scaffold(body: A2uiSurface(surface: surface!)));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('apply an example surface, then press its button', (
    tester,
  ) async {
    final Surfaces surfaces = await Surfaces.load();
    surfaces.apply(exampleMessages('10-log-steps.json'));
    expect(surfaces.ids(), ['inline-1']);
    expect(surfaces.metadata(), contains('a2uiRendererCapabilities'));
    await tester.pumpWidget(wrap(surfaces, 'inline-1'));
    await tester.tap(find.text('记 5000 步'));
    await tester.pumpAndSettle();
    final outbound = surfaces.takeOutbound();
    expect(outbound, hasLength(1));
    final action = (outbound.single as ActionMessage).action;
    expect(action.name, 'quickLog');
  });

  test('a rejected message lands in rejected and costs nothing else', () async {
    final Surfaces surfaces = await Surfaces.load();
    surfaces.apply([
      {
        'version': '1.0',
        'updateComponents': {
          'surfaceId': 'x',
          'components': [
            {'id': 'a', 'component': 'Nope'},
          ],
        },
      },
    ]);
    expect(surfaces.rejected, isNotEmpty);
  });

  testWidgets('clear empties queued outbound messages', (tester) async {
    final Surfaces surfaces = await Surfaces.load();
    surfaces.apply(exampleMessages('10-log-steps.json'));
    await tester.pumpWidget(wrap(surfaces, 'inline-1'));
    await tester.tap(find.text('记 5000 步'));
    await tester.pumpAndSettle();
    surfaces.clear();
    expect(surfaces.takeOutbound(), isEmpty);
  });
}
