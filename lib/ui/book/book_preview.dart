/// Hooks of the web preview (`lib/main_preview.dart`), a design tool: they
/// freeze a page change or start a page scrolled, so a shot shows one exact
/// frame. The app never sets them; at their defaults they change nothing.
abstract final class BookPreview {
  /// With [turnFrom] set, the first [BookTurnSwitcher] built shows the change
  /// from page [turnFrom] to its own index, frozen at [turnT] (0 the tap, 1
  /// settled). Preview `?turn=<from>&t=<0..1>`.
  static int? turnFrom;

  /// The frozen point of the change, 0 to 1 of `BookMotion.total`.
  static double turnT = 1;

  /// Every [BookPage] starts scrolled this far. Preview `?scroll=<dp>`.
  static double scroll = 0;

  /// Back to the defaults (tests).
  static void reset() {
    turnFrom = null;
    turnT = 1;
    scroll = 0;
  }
}
