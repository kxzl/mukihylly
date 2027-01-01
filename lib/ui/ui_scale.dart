import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../models/app_settings.dart';

/// The "Text and button size" setting at work.
///
/// The whole interface is laid out as if the phone were [factor] times
/// smaller and then drawn [factor] times bigger, so text, icons, buttons,
/// gaps and pictures all change together and every layout rule (columns, wraps,
/// ellipsis) reacts the way it does on a narrower phone (below 1, a wider
/// one). The phone's own font size multiplies on top; [maxTotal] keeps the two
/// together from breaking a layout.
///
/// At [UiSize.normal] nothing is wrapped, so the default costs nothing.
class UiScale extends InheritedWidget {
  const UiScale({
    super.key,
    required this.factor,
    required this.textFactor,
    required super.child,
  });

  /// The most the phone's font size and this setting may multiply to.
  static const double maxTotal = 2.0;

  /// Text is never drawn smaller than this times its base size, whether the
  /// phone's font size makes it small alone or together with this setting.
  static const double minPhoneText = 0.85;

  /// The step's multiplier (0.87, 1, 1.15 or 1.3).
  final double factor;

  /// The text growth the user sees: the step times the phone's font size.
  final double textFactor;

  /// How much bigger than its base size text looks under [context]: the step
  /// times the phone's font size. Layouts that give way to text at large
  /// sizes read this, not `MediaQuery.textScalerOf`, which no longer holds
  /// the step.
  static double textFactorOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<UiScale>()?.textFactor ??
      MediaQuery.textScalerOf(context).scale(1);

  /// The phone's font scale limited so that [factor] times it stays at most
  /// [maxTotal], and neither it nor that product goes under [minPhoneText].
  static double clampPhoneText(double phone, double factor) =>
      phone.clamp(_leastPhoneText(factor), _mostPhoneText(factor));

  static double _leastPhoneText(double factor) =>
      minPhoneText / math.min(1, factor);

  static double _mostPhoneText(double factor) =>
      math.max(_leastPhoneText(factor), maxTotal / factor);

  /// The size step's multiplier under [context]: 1 where there is none.
  static double factorOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<UiScale>()?.factor ?? 1;

  /// From this text growth on, pages give way to the mugs: a low scene, two
  /// mugs in a row, one filter button.
  static const double roomyTextFactor = 1.3;

  /// And below this layout width, whatever the text size.
  static const double roomyWidth = 340;

  /// True when the text is large or the screen very narrow.
  static bool isRoomy(BuildContext context) =>
      textFactorOf(context) >= roomyTextFactor ||
      MediaQuery.sizeOf(context).width < roomyWidth;

  /// The most the words of the buttons over a list grow on a roomy page, so
  /// that the first mug still fits under them. With the size step on top it
  /// is still well over the normal size.
  static const double roomyButtonText = 1.2;

  @override
  bool updateShouldNotify(UiScale old) =>
      old.factor != factor || old.textFactor != textFactor;
}

/// Puts [UiScale] around [child] for [size]. Goes in `MaterialApp.builder`,
/// above the navigator, so pages, dialogs, menus and toasts all grow.
class UiScaleZoom extends StatelessWidget {
  const UiScaleZoom({super.key, required this.size, required this.child});

  final UiSize size;
  final Widget child;

  /// The key of the zoom wrapper; there is none at [UiSize.normal].
  static const Key zoomKey = ValueKey('ui-zoom');

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final factor = size.factor;
    final phone = UiScale.clampPhoneText(media.textScaler.scale(1), factor);
    final textFactor = phone * factor;
    final clamped = media.copyWith(
      textScaler: media.textScaler.clamp(
        minScaleFactor: UiScale._leastPhoneText(factor),
        maxScaleFactor: UiScale._mostPhoneText(factor),
      ),
    );
    if (factor == 1) {
      return UiScale(
        factor: 1,
        textFactor: textFactor,
        child: MediaQuery(data: clamped, child: child),
      );
    }
    // The layout sees a phone [factor] times smaller; the picture is drawn
    // [factor] times bigger. Insets shrink with the screen, the pixel ratio
    // grows so pictures still decode at the pixels they are drawn at. Below 1
    // it is the other way round: the layout is larger than the screen.
    EdgeInsets inner(EdgeInsets e) => EdgeInsets.fromLTRB(
      e.left / factor,
      e.top / factor,
      e.right / factor,
      e.bottom / factor,
    );
    final layoutSize = media.size / factor;
    return UiScale(
      factor: factor,
      textFactor: textFactor,
      child: MediaQuery(
        data: clamped.copyWith(
          size: layoutSize,
          devicePixelRatio: media.devicePixelRatio * factor,
          padding: inner(media.padding),
          viewPadding: inner(media.viewPadding),
          viewInsets: inner(media.viewInsets),
          systemGestureInsets: inner(media.systemGestureInsets),
        ),
        child: ClipRect(
          key: zoomKey,
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: layoutSize.width,
            maxWidth: layoutSize.width,
            minHeight: layoutSize.height,
            maxHeight: layoutSize.height,
            child: Transform.scale(
              scale: factor,
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: layoutSize.width,
                height: layoutSize.height,
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The text scaler for a short word on a piece that cannot grow far (a tab,
/// the ribbon, the Back corner): text of [size] follows the settings up to
/// [most] dp on screen, and never goes below [size].
TextScaler cappedTextScaler(
  BuildContext context,
  double size, {
  double most = 21,
}) {
  final zoom =
      context.dependOnInheritedWidgetOfExactType<UiScale>()?.factor ?? 1;
  return MediaQuery.textScalerOf(context)
      .clamp(maxScaleFactor: math.max(1, most / size / zoom));
}
