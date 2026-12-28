import 'package:flutter_test/flutter_test.dart';
import 'package:health_expert_app/main.dart';

void main() {
  testWidgets('the app builds', (tester) async {
    await tester.pumpWidget(const HealthExpertRoot(title: 'HealthExpert'));
    expect(find.text('HealthExpert'), findsOneWidget);
  });
}
