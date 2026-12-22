import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

// ignore: deprecated_member_use
import 'package:flutter/material.dart' show Theme;

import '../theme/app_theme.dart';

/// Fills the engine's glyph atlas while the app is idle.
///
/// The first time a screen draws a text style, the raster thread has to draw
/// every glyph of it into the atlas, and that shows as a slow first frame.
/// Shortly after start, when no frame is waiting, this draws one line per text
/// style of the theme, once, in a colour that is 1/255 opaque, so nothing can
/// be seen. The atlas keeps the glyphs for the screens that come later. The
/// [child] stays where it is in the tree all along, so nothing below is built
/// anew.
///
/// The styles carry the bundled fonts (Patrick Hand for the titles and big
/// numbers, Nunito for the rest), so this also decodes both font files and
/// every Nunito weight of the theme.
class GlyphWarmUp extends StatefulWidget {
  const GlyphWarmUp({
    super.key,
    required this.child,
    this.checkEvery = const Duration(milliseconds: 500),
  });

  final Widget child;

  /// How often to look for an idle moment, until one is found.
  final Duration checkEvery;

  /// The letters, digits and signs that the app's text uses most.
  static const String glyphs =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz'
      '0123456789 .,:;!?%&()+-/\'"ÅÄÖåäö'
      'ÆØæøé';

  /// The digits of the big numbers on the Overview tiles.
  static const String digits = '0123456789';

  @override
  State<GlyphWarmUp> createState() => _GlyphWarmUpState();
}

class _GlyphWarmUpState extends State<GlyphWarmUp> {
  Timer? _timer;
  bool _drawing = false;

  @override
  void initState() {
    super.initState();
    // Not before the first frame, so the warm-up never delays the start.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _timer = Timer.periodic(widget.checkEvery, _check);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Draws once, at the first moment nothing animates.
  void _check(Timer timer) {
    if (!mounted) return;
    if (SchedulerBinding.instance.hasScheduledFrame) return;
    timer.cancel();
    _timer = null;
    setState(() => _drawing = true);
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _drawing = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      textDirection: TextDirection.ltr,
      fit: StackFit.passthrough,
      children: [
        widget.child,
        if (_drawing)
          const Positioned(
            left: 0,
            top: 0,
            right: 0,
            child: IgnorePointer(child: ExcludeSemantics(child: _WarmLines())),
          ),
      ],
    );
  }
}

class _WarmLines extends StatelessWidget {
  const _WarmLines();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    // Nearly transparent: the glyphs are drawn but nothing shows.
    final colors = context.appColors;
    final faint = colors.faint;
    final styles = <TextStyle?>[
      theme.headlineSmall,
      // The mug name on Mug detail is Nunito, not hand-lettered.
      theme.headlineMedium,
      theme.titleLarge,
      theme.titleMedium,
      theme.titleSmall,
      theme.bodyLarge,
      theme.bodyMedium,
      theme.bodySmall,
      theme.labelLarge,
      theme.labelSmall,
      // Button labels and the chosen segment ask Nunito for the title weight.
      theme.labelLarge?.copyWith(fontWeight: AppFontWeights.title),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final style in styles)
          if (style != null)
            Text(GlyphWarmUp.glyphs, style: style.copyWith(color: faint)),
        // The big numbers of the Overview tiles are digits only.
        if (theme.displayLarge != null)
          Text(
            GlyphWarmUp.digits,
            style: theme.displayLarge!.copyWith(color: faint),
          ),
        if (theme.displayMedium != null)
          Text(
            GlyphWarmUp.digits,
            style: theme.displayMedium!.copyWith(color: faint),
          ),
      ],
    );
  }
}
