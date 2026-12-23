import 'package:flutter/painting.dart';

import 'app_theme.dart';

/// Samples of a look for people who find it hard to read or see contrast
/// (branch design/clear-look), for the owner to choose from. Not for the app
/// yet: nothing sets [ClearLook.current] outside the picture test.
enum ClearLook {
  /// The normal look of the book.
  off,

  /// A: the book in black on white: thick drawn lines, plain bold letters, a
  /// calmer scene. Pets, the torn strip and the paper tags stay.
  book,

  /// B: as plain and strong as possible: straight lines, no shadows, no
  /// decoration, the scene only a pale picture.
  plain;

  /// The look of the whole app.
  static ClearLook current = ClearLook.off;

  bool get on => this != ClearLook.off;
  bool get isPlain => this == ClearLook.plain;

  /// How strongly the scene pictures are washed towards the paper.
  double get sceneWash => switch (this) {
    ClearLook.off => 0,
    ClearLook.book => .35,
    ClearLook.plain => .62,
  };
}

/// The palettes of [ClearLook].
abstract final class ClearColors {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _black = Color(0xFF000000);

  static final AppColors bookLight = AppColors.light.copyWith(
    paper: _white,
    card: _white,
    card2: const Color(0xFFE4E4E4),
    cover: _white,
    sceneFallback: const Color(0xFFE8E8E8),
    ink: _black,
    inkSoft: const Color(0xFF2E2E2E),
    inkDisabled: const Color(0xFF6B6B6B),
    line: _black,
    pencil: _black,
    inkFixed: _black,
    inkFixedSoft: const Color(0xFF2E2E2E),
    pencilFixed: _black,
    cream: _white,
    cottage: const Color(0xFFA3261A),
    spruce: const Color(0xFF0B5A2C),
    lavender: const Color(0xFF4B3FA0),
    lamp: const Color(0xFFFFC83D),
    heart: const Color(0xFFC2183A),
    primary: const Color(0xFF8E1F14),
    onPrimary: _white,
    tape: const Color(0xFFFFD75E),
    outline: _black,
    danger: const Color(0xFF8E1F14),
    onDanger: _white,
    noteLamp: const Color(0xFFFFF0B8),
    noteLavender: const Color(0xFFE6E2FF),
    noteSpruce: const Color(0xFFD9F2E0),
    noteHeart: const Color(0xFFFFE0E4),
    noteInk: _black,
    noteInkSoft: const Color(0xFF2E2E2E),
    notePencil: _black,
    paperEdge: const Color(0xFF8C8C8C),
  );

  static final AppColors bookDark = AppColors.dark.copyWith(
    paper: _black,
    card: _black,
    card2: const Color(0xFF333333),
    cover: _black,
    sceneFallback: const Color(0xFF1C1C1C),
    ink: _white,
    inkSoft: const Color(0xFFE6E6E6),
    inkDisabled: const Color(0xFF8F8F8F),
    line: _white,
    pencil: _white,
    inkFixed: _black,
    cream: _white,
    cottage: const Color(0xFFFF8A7A),
    spruce: const Color(0xFF5FD38A),
    lavender: const Color(0xFFB9AEFF),
    lamp: const Color(0xFFFFC83D),
    heart: const Color(0xFFFF8FA3),
    primary: const Color(0xFF9E2418),
    onPrimary: _white,
    tape: const Color(0xFFB79A3A),
    outline: _white,
    danger: const Color(0xFFFF8A7A),
    onDanger: _black,
    noteLamp: const Color(0xFF4A3500),
    noteLavender: const Color(0xFF332C66),
    noteSpruce: const Color(0xFF123D24),
    noteHeart: const Color(0xFF5A1626),
    noteInk: _white,
    noteInkSoft: const Color(0xFFE6E6E6),
    notePencil: _white,
    sceneDim: const Color(0x99000000),
    paperEdge: const Color(0xFF8C8C8C),
  );

  static final AppColors plainLight = bookLight.copyWith(
    noteLamp: _white,
    noteLavender: _white,
    noteSpruce: _white,
    noteHeart: _white,
  );

  static final AppColors plainDark = bookDark.copyWith(
    noteLamp: _black,
    noteLavender: _black,
    noteSpruce: _black,
    noteHeart: _black,
  );

  static AppColors of(ClearLook look, {required bool dark}) => switch (look) {
    ClearLook.off => dark ? AppColors.dark : AppColors.light,
    ClearLook.book => dark ? bookDark : bookLight,
    ClearLook.plain => dark ? plainDark : plainLight,
  };
}
