import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:a2ui_flutter/basic_catalog.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../surfaces.dart';

/// One surface on screen, drawn by the A2UI Flutter SDK.
///
/// Listens to [Surfaces] so the surface appears the moment it is created;
/// what is inside it is the SDK's to keep current. Markdown is supplied
/// here because A2UI 1.0's `Text` is Markdown — a heading is
/// `### 今日概览` — and the SDK renders it with what the app gives.
class HealthSurface extends StatelessWidget {
  const HealthSurface({
    super.key,
    required this.surfaces,
    required this.surfaceId,
    this.interactive = true,
  });

  final Surfaces surfaces;
  final String surfaceId;
  final bool interactive;

  @override
  Widget build(BuildContext context) {
    final bool reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return ListenableBuilder(
      listenable: surfaces,
      builder: (context, _) {
        if (!surfaces.has(surfaceId)) return const SizedBox.shrink();
        final SurfaceModel<ComponentImplementation> surface = surfaces.get(
          surfaceId,
        )!;
        // A short, finite fade-and-rise as a surface first grows in. Data
        // updates afterwards re-render the same subtree without replaying it.
        return TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: 1),
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 340),
          curve: Curves.easeOutCubic,
          builder: (context, t, child) => Opacity(
            opacity: t,
            child: Transform.translate(
              offset: Offset(0, (1 - t) * 8),
              child: child,
            ),
          ),
          child: A2uiMarkdown(
            builder: _markdown,
            child: IgnorePointer(
              ignoring: !interactive,
              child: A2uiSurface(surface: surface),
            ),
          ),
        );
      },
    );
  }
}

Widget _markdown(BuildContext context, String markdown, TextStyle style) =>
    MarkdownBody(data: markdown);
