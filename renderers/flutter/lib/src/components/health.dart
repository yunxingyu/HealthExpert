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
/// metric card, a progress ring, a sleep summary and a piece of advice look
/// like — and how they move when the record behind them changes. They mirror
/// `renderers/react/src/components/health.tsx` and the `--he-*` tokens of
/// `renderers/react/src/styles.css`.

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

bool _reducedMotion(BuildContext context) =>
    MediaQuery.maybeOf(context)?.disableAnimations ?? false;

/* --------------------------------------------------------------------------
 * Number formatting for the count-up
 * -------------------------------------------------------------------------- */

class _ParsedNumber {
  const _ParsedNumber(this.value, this.decimals, this.grouped);

  final double value;
  final int decimals;
  final bool grouped;
}

_ParsedNumber? _parseNumber(String? text) {
  if (text == null) return null;
  final RegExpMatch? match = RegExp(
    r'^([+-]?)(\d[\d,]*(?:\.\d+)?)$',
  ).firstMatch(text.trim());
  if (match == null) return null;
  final String digits = match.group(2)!.replaceAll(',', '');
  final double? value = double.tryParse(
    '${match.group(1) == '-' ? '-' : ''}$digits',
  );
  if (value == null) return null;
  final int dot = digits.indexOf('.');
  return _ParsedNumber(
    value,
    dot < 0 ? 0 : digits.length - dot - 1,
    match.group(2)!.contains(','),
  );
}

String _formatNumber(double value, int decimals, bool grouped) {
  final String fixed = value.abs().toStringAsFixed(decimals);
  if (!grouped) return '${value < 0 ? '-' : ''}$fixed';
  final List<String> parts = fixed.split('.');
  final String whole = parts.first.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return '${value < 0 ? '-' : ''}$whole${parts.length > 1 ? '.${parts[1]}' : ''}';
}

/* --------------------------------------------------------------------------
 * Palette
 * -------------------------------------------------------------------------- */

/// The health palette for the ambient brightness.
class _Tone {
  const _Tone({
    required this.isDark,
    required this.surface,
    required this.surface2,
    required this.surface3,
    required this.ink,
    required this.inkMuted,
    required this.inkFaint,
    required this.line,
    required this.lineStrong,
    required this.accent,
    required this.accentBright,
    required this.accentSoft,
    required this.accentInk,
    required this.teal,
    required this.positive,
    required this.positiveSoft,
    required this.caution,
    required this.cautionSoft,
    required this.critical,
    required this.criticalSoft,
    required this.warm,
    required this.warmSoft,
  });

  final bool isDark;
  final Color surface;
  final Color surface2;
  final Color surface3;
  final Color ink;
  final Color inkMuted;
  final Color inkFaint;
  final Color line;
  final Color lineStrong;
  final Color accent;
  final Color accentBright;
  final Color accentSoft;
  final Color accentInk;
  final Color teal;
  final Color positive;
  final Color positiveSoft;
  final Color caution;
  final Color cautionSoft;
  final Color critical;
  final Color criticalSoft;
  final Color warm;
  final Color warmSoft;

  static _Tone of(BuildContext context) {
    if (Theme.of(context).brightness == Brightness.dark) {
      return const _Tone(
        isDark: true,
        surface: HealthColors.surfaceDark,
        surface2: HealthColors.surface2Dark,
        surface3: HealthColors.surface3Dark,
        ink: HealthColors.inkDark,
        inkMuted: HealthColors.inkMutedDark,
        inkFaint: HealthColors.inkFaintDark,
        line: HealthColors.lineDark,
        lineStrong: HealthColors.lineStrongDark,
        accent: HealthColors.accentDark,
        accentBright: HealthColors.accentBrightDark,
        accentSoft: HealthColors.accentSoftDark,
        accentInk: HealthColors.accentInkDark,
        teal: HealthColors.tealDark,
        positive: HealthColors.positiveDark,
        positiveSoft: HealthColors.positiveSoftDark,
        caution: HealthColors.cautionDark,
        cautionSoft: HealthColors.cautionSoftDark,
        critical: HealthColors.criticalDark,
        criticalSoft: HealthColors.criticalSoftDark,
        warm: HealthColors.warmDark,
        warmSoft: HealthColors.warmSoftDark,
      );
    }
    return const _Tone(
      isDark: false,
      surface: HealthColors.surface,
      surface2: HealthColors.surface2,
      surface3: HealthColors.surface3,
      ink: HealthColors.ink,
      inkMuted: HealthColors.inkMuted,
      inkFaint: HealthColors.inkFaint,
      line: HealthColors.line,
      lineStrong: HealthColors.lineStrong,
      accent: HealthColors.accent,
      accentBright: HealthColors.accentBright,
      accentSoft: HealthColors.accentSoft,
      accentInk: HealthColors.accentInk,
      teal: HealthColors.teal,
      positive: HealthColors.positive,
      positiveSoft: HealthColors.positiveSoft,
      caution: HealthColors.caution,
      cautionSoft: HealthColors.cautionSoft,
      critical: HealthColors.critical,
      criticalSoft: HealthColors.criticalSoft,
      warm: HealthColors.warm,
      warmSoft: HealthColors.warmSoft,
    );
  }
}

/// One domain's colour family: the main hue, its bright end and its tint.
class _Hue {
  const _Hue({required this.main, required this.bright, required this.soft});

  final Color main;
  final Color bright;
  final Color soft;
}

enum _Domain { steps, sleep, heart, water, food, general }

_Domain _domainForLabel(String label) {
  if (RegExp(r'步|走|运动|活动|消耗').hasMatch(label)) return _Domain.steps;
  if (label.contains('睡')) return _Domain.sleep;
  if (label.contains('心')) return _Domain.heart;
  if (RegExp(r'水|饮').hasMatch(label)) return _Domain.water;
  if (RegExp(r'食|卡|热|蛋白|营养').hasMatch(label)) return _Domain.food;
  return _Domain.general;
}

_Hue _hueFor(_Domain domain, _Tone tone) {
  final bool dark = tone.isDark;
  return switch (domain) {
    _Domain.steps => _Hue(
      main: tone.accent,
      bright: tone.accentBright,
      soft: tone.accentSoft,
    ),
    _Domain.sleep => _Hue(
      main: dark ? HealthColors.adviceSleepDark : HealthColors.adviceSleep,
      bright: dark
          ? HealthColors.adviceSleepBrightDark
          : HealthColors.adviceSleepBright,
      soft: dark ? HealthColors.adviceSleepSoftDark : HealthColors.adviceSleepSoft,
    ),
    _Domain.heart => _Hue(
      main: dark ? HealthColors.adviceHeartDark : HealthColors.adviceHeart,
      bright: dark
          ? HealthColors.adviceHeartBrightDark
          : HealthColors.adviceHeartBright,
      soft: dark ? HealthColors.adviceHeartSoftDark : HealthColors.adviceHeartSoft,
    ),
    _Domain.water => _Hue(
      main: dark ? HealthColors.adviceWaterDark : HealthColors.adviceWater,
      bright: dark
          ? HealthColors.adviceWaterBrightDark
          : HealthColors.adviceWaterBright,
      soft: dark ? HealthColors.adviceWaterSoftDark : HealthColors.adviceWaterSoft,
    ),
    _Domain.food => _Hue(
      main: dark ? HealthColors.adviceFoodDark : HealthColors.adviceFood,
      bright: dark
          ? HealthColors.adviceFoodBrightDark
          : HealthColors.adviceFoodBright,
      soft: dark ? HealthColors.adviceFoodSoftDark : HealthColors.adviceFoodSoft,
    ),
    _Domain.general => _Hue(
      main: tone.accent,
      bright: tone.accentBright,
      soft: tone.accentSoft,
    ),
  };
}

IconData _metricIcon(_Domain domain) => switch (domain) {
  _Domain.steps => Icons.directions_walk_rounded,
  _Domain.sleep => Icons.bedtime_rounded,
  _Domain.heart => Icons.favorite_rounded,
  _Domain.water => Icons.water_drop_rounded,
  _Domain.food => Icons.restaurant_menu_rounded,
  _Domain.general => Icons.eco_rounded,
};

BoxDecoration _cardDecoration(
  _Tone tone,
  _Hue hue, {
  double radius = 16,
}) => BoxDecoration(
  gradient: LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color.lerp(tone.surface, hue.soft, tone.isDark ? 0.32 : 0.42)!,
      tone.surface,
    ],
  ),
  border: Border.all(
    color: tone.isDark
        ? Colors.white.withValues(alpha: 0.08)
        : tone.line.withValues(alpha: 0.9),
  ),
  borderRadius: BorderRadius.circular(radius),
  boxShadow: [
    BoxShadow(
      color: tone.ink.withValues(alpha: tone.isDark ? 0.28 : 0.07),
      blurRadius: 18,
      offset: const Offset(0, 6),
    ),
  ],
);

TextStyle _tabular(TextStyle style) => style.copyWith(
  fontFeatures: const [FontFeature.tabularFigures()],
);

/* --------------------------------------------------------------------------
 * MetricCard
 * -------------------------------------------------------------------------- */

/// One number that matters: label over value, unit beside it, an optional
/// change line under it, and a domain glyph that gives the card a personality.
class HealthMetricCard extends StatefulWidget {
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
  State<HealthMetricCard> createState() => _HealthMetricCardState();
}

class _HealthMetricCardState extends State<HealthMetricCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  _ParsedNumber? _to;
  double _from = 0;
  bool _animating = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    )..value = 1;
  }

  @override
  void didUpdateWidget(covariant HealthMetricCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value == widget.value) return;
    final _ParsedNumber? next = _parseNumber(widget.value);
    if (next == null || _reducedMotion(context)) {
      _animating = false;
      _to = next;
      _controller.value = 1;
      return;
    }
    _from = _parseNumber(oldWidget.value)?.value ?? 0;
    _to = next;
    _animating = true;
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _display() {
    if (widget.value == null) return '—';
    final _ParsedNumber? to = _to;
    if (!_animating || to == null || _controller.value >= 1) {
      return widget.value!;
    }
    final double t = Curves.easeOutCubic.transform(_controller.value);
    final double shown = _from + (to.value - _from) * t;
    return _formatNumber(shown, to.decimals, to.grouped);
  }

  @override
  Widget build(BuildContext context) {
    final _Tone tone = _Tone.of(context);
    final String label = _text(widget.label);
    final _Domain domain = _domainForLabel(label);
    final _Hue hue = _hueFor(domain, tone);
    final String unitText = _text(widget.unit);
    final String deltaText = _text(widget.delta);
    final bool isUp = RegExp(r'^[+＋↑]').hasMatch(deltaText.trim());
    final bool isDown = RegExp(r'^[-−↓]').hasMatch(deltaText.trim());
    final Color deltaColor = isUp
        ? (tone.isDark ? HealthColors.positiveDark : tone.positive)
        : isDown
        ? (tone.isDark ? HealthColors.cautionDark : tone.caution)
        : tone.inkMuted;
    final Color deltaSoft = isUp
        ? (tone.isDark ? HealthColors.positiveSoftDark : tone.positiveSoft)
        : isDown
        ? (tone.isDark ? HealthColors.cautionSoftDark : tone.cautionSoft)
        : (tone.isDark ? HealthColors.surface2Dark : tone.surface2);

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 13),
      decoration: _cardDecoration(tone, hue),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: tone.inkMuted,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: Color.lerp(
                    tone.surface,
                    hue.soft,
                    tone.isDark ? 0.72 : 0.86,
                  ),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: hue.main.withValues(alpha: 0.16)),
                ),
                child: Icon(_metricIcon(domain), size: 17, color: hue.main),
              ),
            ],
          ),
          const SizedBox(height: 4),
          AnimatedBuilder(
            animation: _controller,
            builder: (context, _) => Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Flexible(
                  child: Text(
                    _display(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _tabular(
                      TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: tone.ink,
                        height: 1.12,
                        letterSpacing: -0.8,
                      ),
                    ),
                  ),
                ),
                if (unitText.isNotEmpty) ...[
                  const SizedBox(width: 5),
                  Text(
                    unitText,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: tone.inkFaint,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (deltaText.isNotEmpty) ...[
            const SizedBox(height: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: deltaSoft,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isUp || isDown) ...[
                    Icon(
                      isUp
                          ? Icons.north_east_rounded
                          : Icons.south_east_rounded,
                      size: 12,
                      color: deltaColor,
                    ),
                    const SizedBox(width: 2),
                  ],
                  Flexible(
                    child: Text(
                      deltaText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: deltaColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/* --------------------------------------------------------------------------
 * GoalProgress
 * -------------------------------------------------------------------------- */

/// A goal as a ring and numbers: current against target, with how far is left.
class HealthGoalProgress extends StatefulWidget {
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
  State<HealthGoalProgress> createState() => _HealthGoalProgressState();
}

class _HealthGoalProgressState extends State<HealthGoalProgress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  double _from = 0;
  double _to = 0;
  bool _animating = false;

  double get _ratio {
    final double? target = widget.target;
    final double? current = widget.current;
    if (target == null || target <= 0 || current == null) return 0;
    return (current / target).clamp(0.0, 1.0);
  }

  @override
  void initState() {
    super.initState();
    _from = _to = _ratio;
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 750),
    )..value = 1;
  }

  @override
  void didUpdateWidget(covariant HealthGoalProgress oldWidget) {
    super.didUpdateWidget(oldWidget);
    final double next = _ratio;
    if (next == _to) return;
    if (_reducedMotion(context)) {
      _animating = false;
      _from = _to = next;
      _controller.value = 1;
      return;
    }
    _from = _shown();
    _to = next;
    _animating = true;
    _controller.forward(from: 0);
  }

  double _shown() {
    if (!_animating || _controller.value >= 1) return _to;
    final double t = Curves.easeOutCubic.transform(_controller.value);
    return _from + (_to - _from) * t;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final _Tone tone = _Tone.of(context);
    final String label = _text(widget.label);
    final _Domain domain = _domainForLabel(label);
    final _Hue hue = _hueFor(domain, tone);
    final double? target = widget.target;
    final double? current = widget.current;
    final bool hasTarget = target != null && target > 0;
    final double ratio = _ratio;
    final bool complete = hasTarget && ratio >= 1;
    final String unitText = _text(widget.unit);
    final double? remaining = hasTarget && current != null
        ? math.max(0, target - current)
        : null;
    final String remainingText = remaining == null
        ? ''
        : remaining == remaining.roundToDouble()
        ? remaining.toInt().toString()
        : remaining.toStringAsFixed(1);
    final String hint = complete
        ? '今日目标已达成，保持这个节奏'
        : remaining != null
        ? '还差 $remainingText${unitText.isEmpty ? '' : ' $unitText'}'
        : hasTarget
        ? '等待记录当前进度'
        : '设定目标后自动计算进度';
    final String badge = complete
        ? '已达成'
        : hasTarget
        ? '进行中'
        : '未设目标';
    final TextStyle numbersStyle = _tabular(
      TextStyle(
        fontSize: 12.8,
        fontWeight: FontWeight.w600,
        color: tone.inkMuted,
      ),
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: _cardDecoration(tone, hue),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final double shown = _shown();
              return SizedBox(
                width: 62,
                height: 62,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(
                      size: const Size(62, 62),
                      painter: _RingPainter(
                        value: shown,
                        track: Color.lerp(tone.surface2, hue.main, 0.12)!,
                        hue: hue.main,
                        bright: hue.bright,
                      ),
                    ),
                    Text(
                      hasTarget ? '${(shown * 100).round()}%' : '—',
                      style: _tabular(
                        TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                          color: tone.ink,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.8,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.1,
                          color: tone.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: complete
                            ? (tone.isDark
                                  ? HealthColors.positiveSoftDark
                                  : tone.positiveSoft)
                            : Color.lerp(
                                tone.surface,
                                hue.soft,
                                tone.isDark ? 0.72 : 0.8,
                              ),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (complete) ...[
                            Icon(Icons.check_rounded, size: 11, color: tone.positive),
                            const SizedBox(width: 2),
                          ],
                          Text(
                            badge,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: complete ? tone.positive : hue.main,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        _number(current),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: numbersStyle,
                      ),
                    ),
                    Text(' / ', style: numbersStyle),
                    Flexible(
                      child: Text(
                        _number(target),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: numbersStyle,
                      ),
                    ),
                    if (unitText.isNotEmpty) ...[
                      const SizedBox(width: 4),
                      Text(
                        unitText,
                        style: numbersStyle.copyWith(color: tone.inkFaint),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: ratio,
                    minHeight: 6,
                    backgroundColor: Color.lerp(tone.surface2, hue.main, 0.12),
                    color: hue.main,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  hint,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.8,
                    height: 1.35,
                    color: tone.inkFaint,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.value,
    required this.track,
    required this.hue,
    required this.bright,
  });

  final double value;
  final Color track;
  final Color hue;
  final Color bright;

  @override
  void paint(Canvas canvas, Size size) {
    const double stroke = 6;
    final Rect rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      size.height - stroke,
    );
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = track,
    );
    if (value <= 0) return;
    final Paint fill = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: math.pi * 1.5,
        colors: [hue, bright],
      ).createShader(rect);
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * value.clamp(0.0, 1.0),
      false,
      fill,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.value != value ||
      oldDelegate.track != track ||
      oldDelegate.hue != hue ||
      oldDelegate.bright != bright;
}

/* --------------------------------------------------------------------------
 * AdviceCard
 * -------------------------------------------------------------------------- */

/// One piece of advice: a domain glyph, its tag, a title and the body.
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
    final _Hue hue = _adviceHue(tagText, tone);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: _cardDecoration(tone, hue),
      child: Stack(
        children: [
          Positioned(
            top: -38,
            right: -30,
            child: Container(
              width: 110,
              height: 110,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    hue.main.withValues(alpha: 0.2),
                    hue.main.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: Color.lerp(
                      tone.surface,
                      hue.soft,
                      tone.isDark ? 0.72 : 0.84,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: hue.main.withValues(alpha: 0.14)),
                  ),
                  child: Icon(_adviceIcon(tagText), color: hue.main, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            _text(title),
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.2,
                              color: tone.ink,
                            ),
                          ),
                          if (tagText.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: hue.main.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                tagText,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: hue.main,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _text(body),
                        style: TextStyle(
                          fontSize: 13.8,
                          color: tone.inkMuted,
                          height: 1.6,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/* --------------------------------------------------------------------------
 * SleepSummary
 * -------------------------------------------------------------------------- */

/// Last night, on one night-sky card: when, how long, how good.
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
    final String qualityText = _text(quality);
    final String? qualityLabel = switch (qualityText) {
      'good' => '睡得好',
      'fair' => '一般',
      'poor' => '睡得差',
      _ => null,
    };
    final (Color, Color)? qualityColors = switch (qualityText) {
      'good' => (const Color(0xFFA3F2C6), const Color(0xFF5EC992)),
      'fair' => (const Color(0xFFFFD98A), const Color(0xFFF2B54D)),
      'poor' => (const Color(0xFFFFB7AD), const Color(0xFFFF7E71)),
      _ => null,
    };
    final TextStyle timeStyle = _tabular(
      const TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.w800,
        color: HealthColors.nightInk,
        height: 1.15,
        letterSpacing: -0.6,
      ),
    );
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: HealthGradients.night,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF17144A).withValues(alpha: 0.34),
            blurRadius: 26,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(painter: const _NightSkyPainter()),
          ),
          Positioned(
            top: 44,
            right: 22,
            child: Icon(
              Icons.nightlight_round,
              size: 36,
              color: HealthColors.nightMoon,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        '昨晚睡眠',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.3,
                          color: HealthColors.nightMuted,
                        ),
                      ),
                    ),
                    if (qualityLabel != null && qualityColors != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: qualityColors.$2.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          qualityLabel,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: qualityColors.$1,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _timeBlock('入睡', _field(bedtime), timeStyle),
                    Padding(
                      padding: const EdgeInsets.only(left: 10, right: 10, bottom: 3),
                      child: Icon(
                        Icons.arrow_forward_rounded,
                        size: 18,
                        color: HealthColors.nightMuted.withValues(alpha: 0.9),
                      ),
                    ),
                    _timeBlock('醒来', _field(wakeup), timeStyle),
                  ],
                ),
                if (duration != null) ...[
                  const SizedBox(height: 9),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.08),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.schedule_rounded,
                          size: 14,
                          color: Color(0xFFC9C4FF),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '$duration 小时',
                          style: const TextStyle(
                            fontSize: 12.2,
                            fontWeight: FontWeight.w600,
                            color: HealthColors.nightInk,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Widget _timeBlock(String cap, String value, TextStyle style) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  mainAxisSize: MainAxisSize.min,
  children: [
    Text(
      cap,
      style: const TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.8,
        color: HealthColors.nightMuted,
      ),
    ),
    const SizedBox(height: 1),
    Text(value, style: style),
  ],
);

class _NightSkyPainter extends CustomPainter {
  const _NightSkyPainter();

  static const List<(double, double, double)> _stars = [
    (0.56, 0.18, 1.1),
    (0.72, 0.30, 0.9),
    (0.86, 0.16, 1.2),
    (0.44, 0.40, 0.8),
    (0.92, 0.48, 0.9),
    (0.64, 0.62, 1.0),
    (0.80, 0.76, 0.8),
    (0.30, 0.62, 0.9),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final Paint star = Paint()..color = Colors.white.withValues(alpha: 0.55);
    for (final (double x, double y, double radius) in _stars) {
      canvas.drawCircle(
        Offset(size.width * x, size.height * y),
        radius,
        star,
      );
    }
    final Path horizon = Path()
      ..moveTo(0, size.height * 0.86)
      ..cubicTo(
        size.width * 0.18,
        size.height * 0.48,
        size.width * 0.34,
        size.height * 0.42,
        size.width * 0.5,
        size.height * 0.64,
      )
      ..cubicTo(
        size.width * 0.66,
        size.height * 0.86,
        size.width * 0.82,
        size.height * 0.74,
        size.width,
        size.height * 0.48,
      );
    canvas.drawPath(
      horizon,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0x38BEB8FF),
    );
  }

  @override
  bool shouldRepaint(covariant _NightSkyPainter oldDelegate) => false;
}

/// The Material icon per advice domain.
IconData _adviceIcon(String tag) => switch (tag) {
  '运动' => Icons.directions_run,
  '睡眠' => Icons.bedtime,
  '饮食' => Icons.restaurant,
  '饮水' => Icons.water_drop,
  _ => Icons.favorite,
};

_Hue _adviceHue(String tag, _Tone tone) {
  final bool dark = tone.isDark;
  return switch (tag) {
    '运动' => _Hue(
      main: dark ? HealthColors.adviceExerciseDark : tone.warm,
      bright: dark ? HealthColors.adviceExerciseBrightDark : tone.warm,
      soft: dark ? HealthColors.adviceExerciseSoftDark : tone.warmSoft,
    ),
    '睡眠' => _Hue(
      main: dark ? HealthColors.adviceSleepDark : HealthColors.adviceSleep,
      bright: dark
          ? HealthColors.adviceSleepBrightDark
          : HealthColors.adviceSleepBright,
      soft: dark ? HealthColors.adviceSleepSoftDark : HealthColors.adviceSleepSoft,
    ),
    '饮食' => _Hue(
      main: dark ? HealthColors.adviceFoodDark : HealthColors.caution,
      bright: dark
          ? HealthColors.adviceFoodBrightDark
          : HealthColors.adviceFoodBright,
      soft: dark ? HealthColors.adviceFoodSoftDark : HealthColors.cautionSoft,
    ),
    '饮水' => _Hue(
      main: dark ? HealthColors.adviceWaterDark : HealthColors.adviceWater,
      bright: dark
          ? HealthColors.adviceWaterBrightDark
          : HealthColors.adviceWaterBright,
      soft: dark ? HealthColors.adviceWaterSoftDark : HealthColors.adviceWaterSoft,
    ),
    _ => _Hue(
      main: tone.accent,
      bright: tone.accentBright,
      soft: tone.accentSoft,
    ),
  };
}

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
