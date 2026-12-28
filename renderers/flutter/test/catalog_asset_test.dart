import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('bundled catalog asset parses as the health catalog', () async {
    final String json = await rootBundle.loadString('assets/catalog.json');
    final Map<String, Object?> doc = jsonDecode(json) as Map<String, Object?>;
    expect(
      doc['catalogId'],
      'https://health-expert.dev/catalogs/a2ui-health/catalog.json',
    );
  });
}
