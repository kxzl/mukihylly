import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/outbox.dart';
import 'package:mukihylly/data/phone_settings.dart';
import 'package:mukihylly/data/relay_client.dart';
import 'package:mukihylly/logic/feedback.dart';
import 'package:mukihylly/models/drafts.dart';

/// Answers what the feedback form asks the phone, until the test ends. Without
/// an answer the form waits a second and a settled page is still empty.
void answerPhoneModel() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(phoneSettingsChannel, (call) async {
    if (call.method != 'phoneModel') throw MissingPluginException();
    return {'android': '15', 'maker': 'Acme', 'model': 'One'};
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(phoneSettingsChannel, null),
  );
}

/// An [Outbox] in memory: real file work does not finish inside the fake clock
/// of a widget test. The draft goes only when the answer is [RelaySent].
class FakeOutbox extends Outbox {
  FakeOutbox({this.draft}) : super(support: () async => Directory.systemTemp);

  ReportDraft? draft;

  /// What [saveReport] was given.
  final List<ReportContent> saves = [];
  final List<(ReportContent, FeedbackDetails?)> sends = [];

  /// Saving fails, as on a full phone.
  bool full = false;

  /// Deleting fails.
  bool stuck = false;

  /// The code no page has been seen showing.
  String? code;

  /// The answer of a send; completed by the test.
  Completer<RelayAnswer> answer = Completer();

  @override
  Future<ReportDraft?> report() async => draft;

  @override
  Future<ReportDraft?> saveReport(ReportContent content) async {
    if (full) throw const FileSystemException('full');
    saves.add(content);
    return draft = _keep(content);
  }

  @override
  Future<void> deleteReport() async {
    if (stuck) throw const FileSystemException('stuck');
    draft = null;
  }

  @override
  Future<String?> sentCode() async => code;

  @override
  Future<void> codeSeen(String seen) async {
    if (code == seen) code = null;
  }

  ReportDraft? _keep(ReportContent content) => content.isEmpty
      ? null
      : ReportDraft(id: 'id', content: content, edited: DateTime(2027));

  @override
  Future<RelayAnswer> sendReport(
    ReportContent content, {
    FeedbackDetails? details,
  }) async {
    sends.add((content, details));
    if (full) return const RelayNotSent(RelayProblem.notSaved);
    draft = _keep(content);
    final result = await answer.future;
    if (result is RelaySent) {
      code = result.code;
      draft = null;
    }
    return result;
  }
}
