/// Every text the user can see. English only. Widgets read their text here.
///
/// Add each text as a `static const`. A text with a number gets one function
/// that returns the whole sentence: never build a sentence from pieces.
abstract final class Strings {
  /// The app name. The Android launcher label is set separately, in
  /// AndroidManifest.xml.
  static const String appName = 'Mukihylly';
}
