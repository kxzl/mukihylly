import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';

/// The bundled font files by family, as the theme names them.
const Map<String, String> bundledFontFiles = {
  AppFonts.hand: 'assets/fonts/PatrickHand-Regular.ttf',
  AppFonts.body: 'assets/fonts/Nunito-Variable.ttf',
};

/// Loads Patrick Hand and Nunito from `assets/fonts`, so text in a widget or
/// golden test is drawn with the real glyphs and widths instead of the Ahem
/// blocks that `flutter test` uses for an unknown family.
///
/// Call it once in `setUpAll`, before the first `testWidgets` body runs
/// (loading inside a test body leaves a frame scheduled at teardown):
///
///     setUpAll(loadBundledFonts);
///
/// Tests that do not call it keep Ahem, so their layout does not change.
Future<void> loadBundledFonts() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final MapEntry(key: family, value: path) in bundledFontFiles.entries) {
    final bytes = File(path).readAsBytesSync();
    final loader = FontLoader(family)
      ..addFont(Future.value(ByteData.sublistView(bytes)));
    await loader.load();
  }
}
