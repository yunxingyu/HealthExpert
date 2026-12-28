import 'dart:math' as math;

import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// The health components, drawn for the A2UI Flutter SDK.
///
/// Each widget is handed resolved values (the SDK's binder has already
/// followed bindings and evaluated functions), so nothing here reads a data
/// model. What is left is what only a health app can do: decide what a
/// metric card, a progress bar, a sleep summary and a piece of advice look
/// like. They mirror `renderers/react/src/components/health.tsx` and the
/// `--he-*` tokens of `renderers/react/src/styles.css`.

String _text(String? value) => value ?? '';

/// A value the host has not sent yet, or an absent one, as the card's face:
/// a dash for a metric that is on its way or unknown.
String _field(String? value) => value ?? '—';

/// `current` / `target` as text: a dash when pending, integral numbers
/// without a trailing `.0`.
String _number(num? value) {
  if (value == null) return '—';
  if (value == value.roundToDouble()) return value.toInt().toString();
  return '$value';
}

/// The health palette for the ambient brightness.
class _Tone {
  const _Tone({
    required this.surface,
    required this.surface2,
    required this.ink,
    required this.inkMuted,
    required this.inkFaint,
    required this.line,
    required this.accent,
    required this.positive,
    required this.positiveSoft,
    required this.caution,
    required this.cautionSoft,
    required this.critical,
    required this.criticalSoft,
    required this.warm,
  });

  final Color surface;
  final Color surface2;
  final Color ink;
  final Color inkMuted;
  final Color inkFaint;
  final Color line;
  final Color accent;
  final Color positive;
  final Color positiveSoft;
  final Color caution;
  final Color cautionSoft;
  final Color critical;
  final Color criticalSoft;
  final Color warm;

  static _Tone of(BuildContext context) {
    if (Theme.of(context).brightness == Brightness.dark) {
      return const _Tone(
        surface: HealthColors.surfaceDark,
        surface2: HealthColors.surface2Dark,
        ink: HealthColors.inkDark,
        inkMuted: HealthColors.inkMutedDark,
        inkFaint: HealthColors.inkFaintDark,
        line: HealthColors.lineDark,
        accent: HealthColors.accentDark,
        positive: HealthColors.positiveDark,
        positiveSoft: HealthColors.positiveSoftDark,
        caution: HealthColors.cautionDark,
        cautionSoft: HealthColors.cautionSoftDark,
        critical: HealthColors.criticalDark,
        criticalSoft: HealthColors.criticalSoftDark,
        warm: HealthColors.warmDark,
      );
    }
    return const _Tone(
      surface: HealthColors.surface,
      surface2: HealthColors.surface2,
      ink: HealthColors.ink,
      inkMuted: HealthColors.inkMuted,
      inkFaint: HealthColors.inkFaint,
      line: HealthColors.line,
      accent: HealthColors.accent,
      positive: HealthColors.positive,
      positiveSoft: HealthColors.positiveSoft,
      caution: HealthColors.caution,
      cautionSoft: HealthColors.cautionSoft,
      critical: HealthColors.critical,
      criticalSoft: HealthColors.criticalSoft,
      warm: HealthColors.warm,
    );
  }
}

BoxDecoration _cardDecoration(_Tone tone) => BoxDecoration(
  color: tone.surface,
  border: Border.all(color: tone.line),
  borderRadius: BorderRadius.circular(14),
);

/// One number that matters: label over value, unit beside it, an optional
/// change line under it.
class HealthMetricCard extends StatelessWidget {
  const HealthMetricCard({
    super.key,
    required this.label,
    required this.value,
    this.unit,
    this.delta,
  });

  final String? label;
  final String? value;
  final String? unit;
  final String? delta;

  @override
  Widget build(BuildContext context) {
    final _Tone tone = _Tone.of(context);
    final String unitText = _text(unit);
    final String deltaText = _text(delta);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: _cardDecoration(tone),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _text(label),
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: tone.inkMuted,
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(height: 2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _field(value),
                style: TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.w800,
                  color: tone.ink,
                  height: 1.15,
                ),
              ),
              if (unitText.isNotEmpty) ...[
                const SizedBox(width: 4),
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    unitText,
                    style: TextStyle(
                      fontSize: 12.8,
                      fontWeight: FontWeight.w600,
                      color: tone.inkFaint,
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (deltaText.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              deltaText,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: tone.positive,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A goal as a bar: current against target, with the numbers beside it.
class HealthGoalProgress extends StatelessWidget {
  const HealthGoalProgress({
    super.key,
    required this.label,
    required this.current,
    required this.target,
    this.unit,
  });

  final String? label;
  final double? current;
  final double? target;
  final String? unit;

  @override
  Widget build(BuildContext context) {
    final _Tone tone = _Tone.of(context);
    final double? target = this.target;
    final double? current = this.current;
    final double ratio = target != null && target > 0 && current != null
        ? math.min(1.0, current / target)
        : 0.0;
    final String unitText = _text(unit);
    final TextStyle numbersStyle = TextStyle(
      fontSize: 12.8,
      fontWeight: FontWeight.w600,
      color: tone.inkMuted,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: _cardDecoration(tone),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  _text(label),
                  style: TextStyle(
                    fontSize: 12.8,
                    fontWeight: FontWeight.w700,
                    color: tone.ink,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(_number(current), style: numbersStyle),
                  Text(' / ', style: numbersStyle),
                  Text(_number(target), style: numbersStyle),
                  if (unitText.isNotEmpty) ...[
                    const SizedBox(width: 4),
                    Text(
                      unitText,
                      style: numbersStyle.copyWith(color: tone.inkFaint),
                    ),
                  ],
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 8,
              backgroundColor: tone.surface2,
              color: tone.accent,
            ),
          ),
        ],
      ),
    );
  }
}

/// One piece of advice: a tag with its own colour, a title, the body.
class HealthAdviceCard extends StatelessWidget {
  const HealthAdviceCard({
    super.key,
    required this.title,
    required this.body,
    this.tag,
  });

  final String? title;
  final String? body;
  final String? tag;

  @override
  Widget build(BuildContext context) {
    final _Tone tone = _Tone.of(context);
    final String tagText = _text(tag);
    final Color accent = _adviceColor(tagText, tone);
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Container(
        decoration: BoxDecoration(
          color: tone.surface,
          border: Border.all(color: tone.line),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 4, color: accent),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(
                          _adviceIcon(tagText),
                          color: accent,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _text(title),
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: tone.ink,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _text(body),
                              style: TextStyle(
                                fontSize: 14,
                                color: tone.inkMuted,
                                height: 1.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Last night, on one card: when, how long, how good.
class HealthSleepSummary extends StatelessWidget {
  const HealthSleepSummary({
    super.key,
    this.bedtime,
    this.wakeup,
    this.duration,
    this.quality,
  });

  final String? bedtime;
  final String? wakeup;
  final String? duration;
  final String? quality;

  @override
  Widget build(BuildContext context) {
    final _Tone tone = _Tone.of(context);
    final String qualityText = _text(quality);
    final String? qualityLabel = switch (qualityText) {
      'good' => '睡得好',
      'fair' => '一般',
      'poor' => '睡得差',
      _ => null,
    };
    final (Color, Color)? qualityColors = switch (qualityText) {
      'good' => (tone.positive, tone.positiveSoft),
      'fair' => (tone.caution, tone.cautionSoft),
      'poor' => (tone.critical, tone.criticalSoft),
      _ => null,
    };
    final TextStyle timesStyle = TextStyle(
      fontSize: 20,
      fontWeight: FontWeight.w800,
      color: tone.ink,
    );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(tone),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(_field(bedtime), style: timesStyle),
              Text(' → ', style: timesStyle),
              Text(_field(wakeup), style: timesStyle),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              if (duration != null)
                Text(
                  '$duration 小时',
                  style: TextStyle(
                    fontSize: 12.8,
                    fontWeight: FontWeight.w600,
                    color: tone.inkMuted,
                  ),
                ),
              if (duration != null && qualityLabel != null)
                const SizedBox(width: 8),
              if (qualityLabel != null && qualityColors != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: qualityColors.$2,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    qualityLabel,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: qualityColors.$1,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The Material icon per advice domain.
IconData _adviceIcon(String tag) => switch (tag) {
  '运动' => Icons.directions_run,
  '睡眠' => Icons.bedtime,
  '饮食' => Icons.restaurant,
  '饮水' => Icons.water_drop,
  _ => Icons.favorite,
};

/// The accent colour per advice domain.
Color _adviceColor(String tag, _Tone tone) => switch (tag) {
  '运动' => tone.warm,
  '睡眠' => HealthColors.adviceSleep,
  '饮食' => tone.caution,
  '饮水' => HealthColors.adviceWater,
  _ => tone.accent,
};

Widget _buildMetricCard(
  BuildContext context,
  ComponentNode<ComponentImplementation> node,
  ComponentProps props,
  ChildWidgetBuilder buildChild,
) => HealthMetricCard(
  label: props.string('label'),
  value: props.string('value'),
  unit: props.string('unit'),
  delta: props.string('delta'),
);

Widget _buildGoalProgress(
  BuildContext context,
  ComponentNode<ComponentImplementation> node,
  ComponentProps props,
  ChildWidgetBuilder buildChild,
) => HealthGoalProgress(
  label: props.string('label'),
  current: props.number('current'),
  target: props.number('target'),
  unit: props.string('unit'),
);

Widget _buildAdviceCard(
  BuildContext context,
  ComponentNode<ComponentImplementation> node,
  ComponentProps props,
  ChildWidgetBuilder buildChild,
) => HealthAdviceCard(
  title: props.string('title'),
  body: props.string('body'),
  tag: props.string('tag'),
);

Widget _buildSleepSummary(
  BuildContext context,
  ComponentNode<ComponentImplementation> node,
  ComponentProps props,
  ChildWidgetBuilder buildChild,
) => HealthSleepSummary(
  bedtime: props.string('bedtime'),
  wakeup: props.string('wakeup'),
  duration: props.string('duration'),
  quality: props.string('quality'),
);

/// Every component the health catalog draws itself, by name — the views
/// `createHealthCatalog` registers over the SDK's basic catalog.
const Map<String, ComponentWidgetBuilder> healthViews = {
  'MetricCard': _buildMetricCard,
  'GoalProgress': _buildGoalProgress,
  'AdviceCard': _buildAdviceCard,
  'SleepSummary': _buildSleepSummary,
};
