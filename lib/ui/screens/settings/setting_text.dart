// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../pencil/pencil.dart';

/// The text styles of the settings screens, all from the pencil kit: real
/// text on the page, Nunito below 20 dp and Patrick Hand from 20 dp. The
/// colours are the snapped palette (`context.pencil`), never the blended one.

/// The ink of a row: the page ink, or the note ink when the text sits on a
/// tinted panel ([onNote], the Scenery plates).
Color _ink(BuildContext context, bool onNote, {required bool soft}) {
  final c = context.pencil.colors;
  if (onNote) return soft ? c.noteInkSoft : c.noteInk;
  return soft ? c.inkSoft : c.ink;
}

/// A row title.
TextStyle settingTitle(
  BuildContext context, {
  bool soft = false,
  bool onNote = false,
}) => pencilLabelStyle(
  context,
  AppTextSizes.field,
  _ink(context, onNote, soft: soft),
  weight: AppFontWeights.title,
).copyWith(height: 1.2);

/// The line under a row title: what the current choice means.
TextStyle settingState(BuildContext context, {bool onNote = false}) =>
    pencilLabelStyle(
      context,
      AppTextSizes.body,
      _ink(context, onNote, soft: true),
      weight: AppFontWeights.body,
    ).copyWith(height: 1.25);

/// An error line: bold ink, as red is for things you tap.
TextStyle settingError(BuildContext context, {bool onNote = false}) =>
    pencilLabelStyle(
      context,
      AppTextSizes.body,
      _ink(context, onNote, soft: false),
      weight: AppFontWeights.title,
    ).copyWith(height: 1.25);

/// What a screen reader says for a row that shows [title] and a [detail]
/// line: the two texts with a pause between them.
String settingLabel(String title, String detail) => [title, detail].join(', ');
