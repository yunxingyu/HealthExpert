import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_expert_renderer/health_expert_renderer.dart';

void main() {
  test('light tokens match the health CSS', () {
    expect(HealthColors.accent, const Color(0xFF1E8E5A));
    expect(HealthColors.ink, const Color(0xFF0C2418));
    expect(HealthColors.paper, const Color(0xFFF2F7F4));
    expect(HealthColors.critical, const Color(0xFFC4362B));
  });
  test('dark tokens match the health CSS dark block', () {
    expect(HealthColors.accentDark, const Color(0xFF5EC992));
    expect(HealthColors.inkDark, const Color(0xFFE6F2EA));
    expect(HealthColors.paperDark, const Color(0xFF081410));
    expect(HealthColors.cautionDark, const Color(0xFFF2B54D));
  });
  test('theme brightness and primary', () {
    expect(HealthTheme.light.brightness, Brightness.light);
    expect(HealthTheme.light.colorScheme.primary, HealthColors.accent);
    expect(HealthTheme.dark.brightness, Brightness.dark);
  });
}
