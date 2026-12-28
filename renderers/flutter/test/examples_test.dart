import 'dart:convert';
import 'dart:io';

import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:health_expert_renderer/health_expert_renderer.dart';
import 'package:material_ui/material_ui.dart';

/// The bundled catalog, loaded once outside the fake-async zone of the
/// widget tests: `rootBundle` caches the Future, and awaiting that cached
/// Future from a second `testWidgets` never completes.
late String catalogJson;

/// A processor holding the surface the example wire JSON creates.
MessageProcessor<ComponentImplementation> processed(String example) {
  final String file = File(
    '../../catalogs/a2ui-health/examples/$example',
  ).readAsStringSync();
  final Map<String, Object?> doc = jsonDecode(file) as Map<String, Object?>;
  final MessageProcessor<ComponentImplementation> processor =
      MessageProcessor<ComponentImplementation>(
        catalogs: [createHealthCatalog(catalogJson)],
        defaultVersion: A2uiProtocolVersion.v1_0,
      );
  processor.processMessagesWithErrors(doc['messages']);
  return processor;
}

Widget wrapFor(
  MessageProcessor<ComponentImplementation> processor,
  String surfaceId,
) {
  final SurfaceModel<ComponentImplementation>? surface = processor.model
      .getSurface(surfaceId);
  return MaterialApp(home: Scaffold(body: A2uiSurface(surface: surface!)));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    catalogJson = await rootBundle.loadString('assets/catalog.json');
  });

  testWidgets('20-sleep-report renders its heading and pending fields', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrapFor(processed('20-sleep-report.json'), 'inline-1'),
    );
    expect(find.text('睡眠报告'), findsOneWidget);
    expect(find.text('—'), findsWidgets);
  });

  testWidgets('10-log-steps renders its metric and button text', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrapFor(processed('10-log-steps.json'), 'inline-1'),
    );
    expect(find.text('记 5000 步'), findsOneWidget);
    expect(find.text('步数'), findsOneWidget);
  });

  testWidgets('30-goal-progress renders its goals', (tester) async {
    await tester.pumpWidget(
      wrapFor(processed('30-goal-progress.json'), 'inline-1'),
    );
    expect(find.text('今日目标'), findsOneWidget);
    expect(find.text('步数目标'), findsOneWidget);
  });

  testWidgets('40-home-overview renders its metric cards', (tester) async {
    await tester.pumpWidget(
      wrapFor(processed('40-home-overview.json'), 'home'),
    );
    expect(find.text('今日概览'), findsOneWidget);
    expect(find.text('静息心率'), findsOneWidget);
  });

  testWidgets('updateDataModel fills the bindings', (tester) async {
    final MessageProcessor<ComponentImplementation> processor = processed(
      '20-sleep-report.json',
    );
    processor.processMessages([
      {
        'version': '1.0',
        'updateDataModel': {
          'surfaceId': 'inline-1',
          'path': '/',
          'value': {
            'health': {
              'bedtime': '23:40',
              'wakeup': '07:10',
              'sleepHours': '7.5',
              'sleepQuality': 'good',
            },
          },
        },
      },
    ]);
    await tester.pumpWidget(wrapFor(processor, 'inline-1'));
    expect(find.text('23:40'), findsOneWidget);
    expect(find.text('睡得好'), findsOneWidget);
  });
}
