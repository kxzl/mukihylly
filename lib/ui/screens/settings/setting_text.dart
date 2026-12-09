// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../pencil/pencil.dart';

/// The text styles of the settings screens, all from the pencil kit: real
/// text on the card, Nunito below 20 dp and Patrick Hand from 20 dp. The
/// colours are the snapped palette (`context.pencil`), never the blended one.

/// The section title of Overview, Settings and Scenery: hand lettering in
/// ink. One style for all three until the kit has a `sectionTitle` token.
TextStyle settingHeading(BuildContext context) => PencilStyle.hand(
  Theme.of(context).textTheme.headlineSmall ?? const TextStyle(),
  AppTextSizes.title,
  context.pencil.colors.ink,
);

/// A row title.
TextStyle settingTitle(BuildContext context, {bool soft = false}) =>
    pencilLabelStyle(
      context,
      AppTextSizes.field,
      soft ? context.pencil.colors.inkSoft : context.pencil.colors.ink,
      weight: AppFontWeights.title,
    ).copyWith(height: 1.2);

/// The line under a row title: what the current choice means.
TextStyle settingState(BuildContext context) => pencilLabelStyle(
  context,
  AppTextSizes.body,
  context.pencil.colors.inkSoft,
  weight: AppFontWeights.body,
).copyWith(height: 1.25);

/// An error line: bold ink, as red is for things you tap.
TextStyle settingError(BuildContext context) => pencilLabelStyle(
  context,
  AppTextSizes.body,
  context.pencil.colors.ink,
  weight: AppFontWeights.title,
).copyWith(height: 1.25);

/// What a screen reader says for a row that shows [title] and a [detail]
/// line: the two texts with a pause between them.
String settingLabel(String title, String detail) => [title, detail].join(', ');
