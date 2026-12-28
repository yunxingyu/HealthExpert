import 'package:flutter_test/flutter_test.dart';
import 'package:health_expert_app/api.dart';
import 'package:health_expert_app/ui/key_gate_page.dart';
import 'package:material_ui/material_ui.dart';

const Meta testMeta = Meta(
  name: 'HealthExpert',
  catalogId: 'https://health-expert.dev/catalogs/a2ui-health/catalog.json',
  defaultModel: 'deepseek-chat',
  keyProvided: false,
  openers: ['我今天走了 8432 步'],
);

void main() {
  testWidgets('the scripted mode button reports key "scripted"', (
    tester,
  ) async {
    String? reported;
    await tester.pumpWidget(
      MaterialApp(
        home: KeyGatePage(meta: testMeta, onKey: (k) => reported = k),
      ),
    );
    await tester.tap(find.text('脚本模式'));
    expect(reported, 'scripted');
  });

  testWidgets('the key form reports the typed key', (tester) async {
    String? reported;
    await tester.pumpWidget(
      MaterialApp(
        home: KeyGatePage(meta: testMeta, onKey: (k) => reported = k),
      ),
    );
    await tester.enterText(find.byType(TextField), 'sk-abc');
    await tester.tap(find.text('使用 Key'));
    expect(reported, 'sk-abc');
  });
}
