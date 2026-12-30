import 'dart:typed_data';

import 'rgba_image.dart';

/// One catalog mug that looks like the scanned one, and how much (cosine of
/// the match vectors, 1.0 is identical).
class MatchCandidate {
  const MatchCandidate(
    this.mugId,
    this.score, {
    this.personal = false,
    this.catalogScore,
  });

  final String mugId;
  final double score;

  /// True when [score] comes from one of the user's own references of this
  /// mug, strong enough to take first place ([ScanDecider.holdScore],
  /// [ScanDecider.holdMargin]). The question then needs a higher score
  /// ([ScanDecider.personalAskScore]), or the catalog alone must be sure
  /// enough ([catalogScore]).
  final bool personal;

  /// When [personal]: what the catalog pictures alone give this mug. A learned
  /// mug must not lose a question it would get without the reference.
  final double? catalogScore;
}

/// What a scan found (`docs/SPEC.md`, section 4, Quick scan).
class MatchResult {
  const MatchResult({
    required this.top,
    required this.autoAdd,
    this.why,
    this.vector,
  });

  /// The closest catalog mugs, best first, up to 5. The second may score
  /// under the ones after it: a mug that only a weak own reference speaks for
  /// ([MugIndex.search]).
  final List<MatchCandidate> top;

  /// True only when the auto-add rule says so: the best mug is sure enough, far
  /// enough ahead of the second, and has no twin.
  final bool autoAdd;

  /// Diagnostics: why [autoAdd] is false (for example `margin 0.020 < 0.048` or
  /// `twin of m-93`). Null when the mug is auto-added.
  final String? why;

  /// The look's match vector, when the matcher gives it: what the phone keeps
  /// as the user's own reference once the user confirms the mug.
  final Float32List? vector;
}

/// A matcher that learns the user's own mugs: a confirmed look's vector is
/// kept as a reference for that mug and lifts only that mug's score.
abstract class LearningMatcher {
  /// Keeps [vector] as a reference for [mugId]. Never throws.
  Future<void> learn(String mugId, Float32List vector);

  /// Drops that reference again (an Undo). Never throws.
  Future<void> unlearn(String mugId, Float32List vector);

  /// The user said that [look] is not [mugId], though a reference of that mug
  /// said so: drops the reference nearest to it and returns it, so an Undo can
  /// keep it again, or null when nothing was dropped. Never throws.
  Future<Float32List?> forget(String mugId, Float32List look);
}

/// Recognises a catalog mug from a picture of it, on the phone.
/// A [MugMatcher] that also takes the 512x512 picture as pixels, so the live
/// scan skips a PNG encode and decode per look.
abstract class PixelMugMatcher implements MugMatcher {
  /// Like [MugMatcher.match], for a picture already in pixels.
  Future<MatchResult> matchPixels(RgbaImage image);
}

abstract class MugMatcher {
  /// [cutout]: the 512x512 RGBA style C cut-out (PNG or WebP bytes) the capture
  /// pipeline already makes. Matches one picture at a time: a second call waits
  /// for the first. Throws [MatcherException] when the picture or the model
  /// cannot be read.
  Future<MatchResult> match(Uint8List cutout);

  /// Stops the model and frees its memory. The matcher is not used afterwards.
  Future<void> dispose();
}

/// The matcher could not do its work (bad picture, a model or vector file that
/// cannot be read). [message] is for logs, not for the user.
class MatcherException implements Exception {
  const MatcherException(this.message);

  final String message;

  @override
  String toString() => 'MatcherException: $message';
}
