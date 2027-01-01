/// What the user has written or picked to send and the relay has not taken
/// yet. Personal text: none of it goes to a log or the diagnostics.
library;

import 'package:flutter/foundation.dart';

/// The two kinds of report; the names are what the relay reads.
enum ReportKind { problem, idea }

/// What the user writes in the feedback form.
@immutable
class ReportContent {
  const ReportContent({
    required this.kind,
    required this.text,
    this.email = '',
    this.withDetails = true,
  });

  final ReportKind kind;
  final String text;

  /// Empty when the user gave none.
  final String email;

  /// The tick "Also send the app version and phone model".
  final bool withDetails;

  /// Nothing worth keeping.
  bool get isEmpty => text.trim().isEmpty && email.trim().isEmpty;

  @override
  bool operator ==(Object other) =>
      other is ReportContent &&
      other.kind == kind &&
      other.text == text &&
      other.email == email &&
      other.withDetails == withDetails;

  @override
  int get hashCode => Object.hash(kind, text, email, withDetails);
}

/// The saved report, in `outbox/report.json`.
@immutable
class ReportDraft {
  const ReportDraft({
    required this.id,
    required this.content,
    required this.created,
    this.refused = false,
  });

  /// Throws on a file of another version or shape.
  factory ReportDraft.fromJson(Map<String, Object?> json) {
    if (json['v'] != 1) throw const FormatException('Unknown version');
    return ReportDraft(
      id: json['id'] as String,
      content: ReportContent(
        kind: ReportKind.values.byName(json['kind'] as String),
        text: json['text'] as String,
        email: json['email'] as String,
        withDetails: json['details'] as bool,
      ),
      created: DateTime.parse(json['created'] as String),
      refused: json['refused'] as bool,
    );
  }

  /// The key for a retry. New whenever [content] changes.
  final String id;
  final ReportContent content;

  /// When the text was first saved; retries and edits do not move it.
  final DateTime created;

  /// The relay said no to exactly this: it is not sent again as it is.
  final bool refused;

  Map<String, Object?> toJson() => {
    'v': 1,
    'id': id,
    'kind': content.kind.name,
    'text': content.text,
    'email': content.email,
    'details': content.withDetails,
    'created': created.toUtc().toIso8601String(),
    'refused': refused,
  };
}

/// Why a photo draft is not sent again as it is.
enum PhotoRefusal {
  /// The relay took something in the request for wrong.
  bad,

  /// The relay did not take the picture: a new one is needed.
  photo,
}

/// The saved photo, described in `outbox/photo.json`.
@immutable
class PhotoDraft {
  const PhotoDraft({
    required this.id,
    required this.mug,
    required this.sha256,
    required this.bytes,
    required this.created,
    this.credit = '',
    this.email = '',
    this.terms = '',
    this.refused,
  });

  /// Throws on a file of another version or shape.
  factory PhotoDraft.fromJson(Map<String, Object?> json) {
    if (json['v'] != 1) throw const FormatException('Unknown version');
    final sha = json['sha256'] as String;
    // It names the file: nothing but a hash may stand there.
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(sha)) {
      throw const FormatException('Not a hash');
    }
    final refused = json['refused'] as String?;
    return PhotoDraft(
      id: json['id'] as String,
      mug: json['mug'] as String,
      sha256: sha,
      bytes: json['bytes'] as int,
      created: DateTime.parse(json['created'] as String),
      credit: json['credit'] as String,
      email: json['email'] as String,
      terms: json['terms'] as String,
      refused: refused == null ? null : PhotoRefusal.values.byName(refused),
    );
  }

  /// The key for a retry. New whenever the photo, the mug, the name, the
  /// e-mail or the accepted terms change.
  final String id;
  final String mug;

  /// Of the photo file, lower case hex.
  final String sha256;
  final int bytes;

  /// When the photo was saved.
  final DateTime created;

  /// The name to show with the photo; empty for none.
  final String credit;
  final String email;

  /// The version of the permission text the user ticked; empty before Send.
  /// A page must not pre-set the tick from this.
  final String terms;
  final PhotoRefusal? refused;

  /// The name of the photo file in the outbox.
  String get fileName => 'photo-${sha256.substring(0, 16)}.jpg';

  Map<String, Object?> toJson() => {
    'v': 1,
    'id': id,
    'mug': mug,
    'sha256': sha256,
    'bytes': bytes,
    'created': created.toUtc().toIso8601String(),
    'credit': credit,
    'email': email,
    'terms': terms,
    'refused': refused?.name,
  };
}
