import 'dart:convert';

import 'package:a2ui_core/a2ui_core.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:health_expert_renderer/health_expert_renderer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late EqualsFunction fn;
  late DataContext context;

  setUp(() async {
    final String json = await rootBundle.loadString('assets/catalog.json');
    final Map<String, Object?> doc = jsonDecode(json) as Map<String, Object?>;
    final FunctionApi signature = Catalog.fromJson(doc).functions['equals']!;
    fn = EqualsFunction(signature);
    context = DataContext(
      DataModel(),
      (name, args, ctx) => throw UnimplementedError(),
      '/',
    );
  });

  Object? run(Object? a, Object? b) => fn.execute({'a': a, 'b': b}, context);

  test('equals compares as text', () {
    expect(run('5', '5'), true);
    expect(run('5', 5), true);
    expect(run('5', '6'), false);
  });

  test('equals is false when either side is empty', () {
    expect(run('', ''), false);
    expect(run(null, 'x'), false);
    expect(run('x', null), false);
    expect(run(null, null), false);
  });
}
