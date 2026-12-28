import 'package:flutter_test/flutter_test.dart';
import 'package:health_expert_renderer/health_expert_renderer.dart';
import 'package:material_ui/material_ui.dart';

Widget wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  testWidgets('MetricCard shows label, value, unit, and a dash when pending', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(HealthMetricCard(label: '步数', value: '8432', unit: '步')),
    );
    expect(find.text('步数'), findsOneWidget);
    expect(find.text('8432'), findsOneWidget);
    expect(find.text('步'), findsOneWidget);
    await tester.pumpWidget(wrap(HealthMetricCard(label: '步数', value: null)));
    expect(find.text('—'), findsOneWidget);
  });

  testWidgets('GoalProgress clamps the ratio', (tester) async {
    await tester.pumpWidget(
      wrap(
        HealthGoalProgress(
          label: '步数目标',
          current: 5000,
          target: 8000,
          unit: '步',
        ),
      ),
    );
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      0.625,
    );
    await tester.pumpWidget(
      wrap(
        HealthGoalProgress(label: '步数目标', current: 9000, target: 8000),
      ),
    );
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      1.0,
    );
    await tester.pumpWidget(
      wrap(
        HealthGoalProgress(label: '步数目标', current: null, target: 8000),
      ),
    );
    expect(find.text('—'), findsOneWidget);
  });

  testWidgets('AdviceCard maps tag to icon and colour', (tester) async {
    await tester.pumpWidget(
      wrap(HealthAdviceCard(title: '动起来', body: '走走', tag: '运动')),
    );
    expect(find.byIcon(Icons.directions_run), findsOneWidget);
    await tester.pumpWidget(
      wrap(HealthAdviceCard(title: '动起来', body: '走走')),
    );
    expect(find.byIcon(Icons.favorite), findsOneWidget);
  });

  testWidgets('SleepSummary maps quality labels and the duration suffix', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        HealthSleepSummary(
          bedtime: '23:40',
          wakeup: '07:10',
          duration: '7.5',
          quality: 'good',
        ),
      ),
    );
    expect(find.text('23:40'), findsOneWidget);
    expect(find.text('7.5 小时'), findsOneWidget);
    expect(find.text('睡得好'), findsOneWidget);
  });
}
