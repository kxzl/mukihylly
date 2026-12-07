/// Every text the user can see. English only. Widgets read their text here.
///
/// Add each text as a `static const`. A text with a number gets one function
/// that returns the whole sentence: never build a sentence from pieces.
abstract final class Strings {
  /// The app name. The Android launcher label is set separately, in
  /// AndroidManifest.xml.
  static const String appName = 'Mukihylly';

  /// The catalog could not be fetched or read.
  static const String catalogLoadFailed = 'Could not load the latest catalog.';

  /// The catalog has a newer format than this app reads.
  static const String catalogNeedsNewApp =
      'Update the app to get the latest catalog.';
}
