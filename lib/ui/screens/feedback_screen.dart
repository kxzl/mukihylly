import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../config.dart';
import '../../data/outbox.dart';
import '../../data/phone_settings.dart';
import '../../data/relay_client.dart';
import '../../logic/feedback.dart';
import '../../logic/relay_code.dart';
import '../../models/drafts.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../pencil/pencil.dart';
import '../pencil/pencil_painters.dart';
import '../ui_scale.dart';
import '../widgets/feedback_dialog.dart';
import '../widgets/sub_page.dart';
import 'settings/setting_segments.dart';
import 'thanks/link_block.dart';

/// The send that a page started and no page has shown the answer of. It lets a
/// page opened again wait for it or show it, so one text is not sent twice.
final Expando<Future<RelayAnswer>> _flights = Expando('feedbackSend');

/// From this many characters on, the form says how many there are.
const int _countFrom = maxReportText - 500;

/// The form that sends a report to the developer. What is typed is saved as it
/// goes, and nothing is sent without a tap on Send.
class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({
    super.key,
    this.outbox,
    this.openUrl = openInBrowser,
    this.versionName = appBuildName,
    this.versionNumber = appBuildNumber,
  });

  /// Null: [debugOutbox], else [Outbox.app].
  final Outbox? outbox;
  final OpenUrl openUrl;
  final String? versionName;
  final String? versionNumber;

  /// For tests that reach the page by its route.
  @visibleForTesting
  static Outbox? debugOutbox;

  /// The pause in typing after which the draft is saved.
  static const Duration savePause = Duration(milliseconds: 500);

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  late final Outbox _outbox =
      widget.outbox ?? FeedbackScreen.debugOutbox ?? Outbox.app;

  final TextEditingController _text = TextEditingController();
  final TextEditingController _email = TextEditingController();

  /// A half-typed address is not told off: only once the box is left.
  final FocusNode _emailFocus = FocusNode();

  /// Brought into view when an answer comes.
  final GlobalKey _answerKey = GlobalKey();

  late final AppLifecycleListener _lifecycle;

  ReportKind _kind = ReportKind.problem;
  bool _withDetails = true;

  /// Null until the draft and the phone's model are read.
  ({String? android, String? phone})? _device;

  Timer? _saveTimer;

  /// True while the form holds something not yet saved.
  bool _dirty = false;

  /// The last save failed: the text is only on the page.
  bool _unsaved = false;
  bool _sending = false;
  bool _copied = false;

  /// The answer on screen; null before a send and after an edit.
  RelayAnswer? _answer;

  /// The draft just deleted, for Undo until the user types or leaves.
  ReportContent? _deleted;

  /// The draft is still on the phone after a tap on Delete.
  bool _notDeleted = false;

  /// The code of an earlier send that no page is known to have shown.
  String? _lastCode;

  ReportContent get _content => ReportContent(
    kind: _kind,
    text: _text.text,
    email: _email.text,
    withDetails: _withDetails,
  );

  @override
  void initState() {
    super.initState();
    // A killed app gets no later chance.
    _lifecycle = AppLifecycleListener(onInactive: () => unawaited(_save()));
    _emailFocus.addListener(_emailFocusChanged);
    unawaited(_load());
  }

  void _emailFocusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    // Reads the fields before they go.
    unawaited(_save());
    // Leaving the page that shows a code counts as having seen it. An app that
    // is killed does not come here.
    final code = switch (_answer) {
      RelaySent(:final code) => code,
      _ => _lastCode,
    };
    if (code != null) unawaited(_outbox.codeSeen(code));
    _emailFocus.dispose();
    _text.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final device = await readPhoneModel();
    ReportDraft? draft;
    try {
      draft = await _outbox.report();
    } catch (_) {
      // Nothing to show; typing says so if it cannot be saved either.
    }
    String? code;
    try {
      code = await _outbox.sentCode();
    } catch (_) {
      // As above.
    }
    if (!mounted) return;
    final flight = _flights[_outbox];
    setState(() {
      _device = device;
      _lastCode = code;
      if (draft != null) {
        _text.text = draft.content.text;
        _email.text = draft.content.email;
        _kind = draft.content.kind;
        _withDetails = draft.content.withDetails;
        if (draft.refused) _answer = const RelayNotSent(RelayProblem.bad);
      }
      _sending = flight != null;
    });
    if (flight != null) await _follow(flight);
  }

  /// A change by the user: save it after a pause, and drop the last answer.
  /// Only [typed] text takes the Undo of a delete away.
  void _changed([VoidCallback? change, bool typed = false]) {
    setState(() {
      change?.call();
      _answer = null;
      _notDeleted = false;
      if (typed) _deleted = null;
    });
    _dirty = true;
    _saveTimer?.cancel();
    _saveTimer = Timer(FeedbackScreen.savePause, () => unawaited(_save()));
  }

  Future<void> _save() async {
    _saveTimer?.cancel();
    if (!_dirty) return;
    _dirty = false;
    var failed = false;
    try {
      await _outbox.saveReport(_content);
    } catch (_) {
      failed = true;
      _dirty = true;
    }
    if (mounted && failed != _unsaved) setState(() => _unsaved = failed);
  }

  /// Throws away what is written, on the phone and then here.
  Future<void> _delete() async {
    _saveTimer?.cancel();
    _dirty = false;
    FocusManager.instance.primaryFocus?.unfocus();
    final content = _content;
    try {
      await _outbox.deleteReport();
    } catch (_) {
      if (!mounted) return;
      setState(() => _notDeleted = true);
      // What is on the page may be newer than what is left on the phone.
      _dirty = true;
      await _save();
      return;
    }
    // Typed on meanwhile: that is a new draft.
    if (!mounted || _content != content) return;
    setState(() {
      _deleted = content;
      _answer = null;
      _notDeleted = false;
      _unsaved = false;
      _text.clear();
      _email.clear();
    });
  }

  void _undo(ReportContent content) => _changed(() {
    _text.text = content.text;
    _email.text = content.email;
    _kind = content.kind;
    _withDetails = content.withDetails;
  }, true);

  Future<void> _send(FeedbackDetails details) async {
    if (_sending) return;
    // A save after the send would bring a sent draft back.
    _saveTimer?.cancel();
    _dirty = false;
    FocusManager.instance.primaryFocus?.unfocus();
    final flight = _outbox.sendReport(
      _content,
      details: _withDetails ? details : null,
    );
    _flights[_outbox] = flight;
    setState(() {
      _sending = true;
      _answer = null;
      _unsaved = false;
      _deleted = null;
      _notDeleted = false;
    });
    await _follow(flight);
  }

  Future<void> _follow(Future<RelayAnswer> flight) async {
    final answer = await flight;
    // Left meanwhile: the next page shows it.
    if (!mounted) return;
    // Nothing was written: leaving the page tries again.
    final notSaved =
        answer is RelayNotSent &&
        answer.problem == RelayProblem.notSaved &&
        !_content.isEmpty;
    if (notSaved) _dirty = true;
    // The page is on its way out: nobody would read it here.
    if (!(ModalRoute.of(context)?.isActive ?? true)) return;
    _flights[_outbox] = null;
    setState(() {
      _sending = false;
      _answer = answer;
      _copied = false;
      if (notSaved) _unsaved = true;
      if (answer is RelaySent) {
        _lastCode = null;
        _text.clear();
        _email.clear();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final shown = _answerKey.currentContext;
      if (shown != null) unawaited(Scrollable.ensureVisible(shown));
    });
  }

  /// The e-mail way, with what is on the page. A mail app that does not open
  /// leaves the address under the button to copy.
  Future<void> _mail(FeedbackDetails details) async {
    unawaited(_save());
    try {
      await widget.openUrl(
        feedbackMailUri(details, text: _text.text, withDetails: _withDetails),
      );
    } catch (_) {
      // No app for it.
    }
  }

  Future<void> _openPrivacy() async {
    try {
      await widget.openUrl(Uri.parse(AppConfig.privacyUrl));
    } catch (_) {
      // No browser: the address is there to copy.
    }
  }

  @override
  Widget build(BuildContext context) {
    final device = _device;
    return SubPage.slivers(
      title: Strings.feedbackTitle,
      slivers: [
        if (device != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.l),
              child: switch (_answer) {
                RelaySent(:final code) => _sent(context, code),
                _ => _form(
                  context,
                  feedbackDetails(
                    device: device,
                    textSize: (UiScale.factorOf(context) * 100).round(),
                    versionName: widget.versionName,
                    versionNumber: widget.versionNumber,
                  ),
                ),
              },
            ),
          ),
      ],
    );
  }

  TextStyle _style(BuildContext context, {bool strong = false}) =>
      pencilLabelStyle(
        context,
        AppTextSizes.body,
        context.pencil.colors.ink,
        weight: strong ? AppFontWeights.title : AppFontWeights.body,
      ).copyWith(height: 1.3);

  Widget _sent(BuildContext context, String code) => Column(
    key: _answerKey,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        liveRegion: true,
        header: true,
        child: Text(
          Strings.feedbackFormSent,
          style: context.pencil.sectionTitle,
        ),
      ),
      const SizedBox(height: AppSpacing.m),
      ..._code(context, Strings.feedbackFormCode, code),
    ],
  );

  /// [code] under [heading], why to keep it, and a button that copies it.
  List<Widget> _code(BuildContext context, String heading, String code) => [
    Text(heading, style: _style(context)),
    _Copyable(code, style: context.pencil.sectionTitle),
    const SizedBox(height: AppSpacing.s),
    Text(Strings.feedbackFormKeep, style: _style(context)),
    const SizedBox(height: AppSpacing.m),
    PencilButton(
      key: const ValueKey('feedback-copy'),
      maxLines: null,
      label: Strings.feedbackFormCopy,
      onPressed: () async {
        await Clipboard.setData(ClipboardData(text: code));
        if (mounted) setState(() => _copied = true);
      },
    ),
    if (_copied)
      Semantics(
        liveRegion: true,
        child: Text(Strings.feedbackFormCopied, style: _style(context)),
      ),
  ];

  Widget _form(BuildContext context, FeedbackDetails details) {
    final length = _text.text.runes.length;
    final detailLines = feedbackDetailLines(details).join('\n');
    final whoReads = '${Strings.feedbackFormPrivate} ${Strings.feedbackFormAi}';
    final email = _email.text.trim();
    final tooLong = length > maxReportText;
    final problem = switch (_answer) {
      RelayNotSent(:final problem) => problem,
      _ => null,
    };
    final noText = _text.text.trim().isEmpty;
    final badEmail = email.isNotEmpty && !validRelayEmail(email);
    final reachedCode = switch (_answer) {
      RelayNotSent(:final reachedCode) => reachedCode,
      _ => null,
    };
    // Why Send is off, or null. Too long has its own line: it changes at every
    // key, so it is not read out.
    final reason = noText
        ? Strings.feedbackFormNeedText
        : !tooLong && badEmail && !_emailFocus.hasFocus
        ? Strings.feedbackFormBadEmail
        : null;
    // While the address is being typed, a tap on Send only leaves its box.
    final VoidCallback? send = _sending || noText || tooLong
        ? null
        : !badEmail
        ? () => unawaited(_send(details))
        : _emailFocus.hasFocus
        ? _emailFocus.unfocus
        : null;
    // The same text would be refused again.
    final refused = problem == RelayProblem.bad;
    final offerMail = (problem != null || tooLong) && _text.text.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_lastCode case final code?) ...[
          ..._code(context, Strings.feedbackFormLastCode, code),
          const SizedBox(height: AppSpacing.l),
        ],
        SettingSegments<ReportKind>(
          enabled: !_sending,
          options: [
            SegmentOption(ReportKind.problem, Strings.feedbackFormProblem),
            SegmentOption(ReportKind.idea, Strings.feedbackFormIdea),
          ],
          value: _kind,
          onChanged: (kind) {
            if (kind != _kind) _changed(() => _kind = kind);
          },
        ),
        const SizedBox(height: AppSpacing.m),
        _Field(
          key: const ValueKey('feedback-text'),
          label: Strings.feedbackFormText,
          controller: _text,
          readOnly: _sending,
          lines: 4,
          onChanged: (_) => _changed(null, true),
        ),
        if (length >= _countFrom && !tooLong)
          Text(
            Strings.feedbackFormCount(length, maxReportText),
            style: _style(context),
          ),
        const SizedBox(height: AppSpacing.m),
        _Field(
          key: const ValueKey('feedback-email'),
          label: Strings.feedbackFormEmail,
          controller: _email,
          focusNode: _emailFocus,
          readOnly: _sending,
          email: true,
          onChanged: (_) => _changed(null, true),
        ),
        const SizedBox(height: AppSpacing.s),
        _Tick(
          key: const ValueKey('feedback-details'),
          label: Strings.feedbackFormDetails,
          value: _withDetails,
          style: _style(context, strong: true),
          onChanged: _sending
              ? null
              : () => _changed(() => _withDetails = !_withDetails),
        ),
        if (_withDetails)
          Padding(
            padding: const EdgeInsets.only(left: AppSpacing.xl),
            child: Text(
              detailLines,
              style: _style(context),
            ),
          ),
        const SizedBox(height: AppSpacing.m),
        Text(
          whoReads,
          style: _style(context),
        ),
        const SizedBox(height: AppSpacing.m),
        Semantics(
          key: _answerKey,
          liveRegion: true,
          container: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final line in [
                if (_unsaved) Strings.feedbackFormUnsaved,
                if (_notDeleted) Strings.feedbackFormNotDeleted,
                if (_sending)
                  Strings.feedbackFormSending
                else if (problem != null)
                  switch (problem) {
                    RelayProblem.full => Strings.feedbackFormFull,
                    RelayProblem.bad => Strings.feedbackFormRefused,
                    RelayProblem.notSaved => Strings.feedbackFormNotSaved,
                    RelayProblem.noAnswer => Strings.feedbackFormNoAnswer,
                    _ => Strings.feedbackFormLater,
                  }
                else
                  ?reason,
                if (!_sending && reachedCode != null)
                  Strings.feedbackFormMaybeSent(reachedCode),
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.s),
                  // A code in it can be selected.
                  child: reachedCode != null && line.contains(reachedCode)
                      ? _Copyable(line, style: _style(context, strong: true))
                      : Text(line, style: _style(context, strong: true)),
                ),
            ],
          ),
        ),
        if (tooLong && !_sending && problem == null)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.s),
            child: Text(
              Strings.feedbackFormTooLong(length, maxReportText),
              style: _style(context, strong: true),
            ),
          ),
        if (!refused)
          PencilButton(
            key: const ValueKey('feedback-send'),
            maxLines: null,
            label: problem == null
                ? Strings.feedbackFormSend
                : Strings.feedbackFormRetry,
            onPressed: send,
          ),
        if (offerMail) ...[
          const SizedBox(height: AppSpacing.m),
          PencilButton(
            key: const ValueKey('feedback-mail-instead'),
            maxLines: null,
            primary: refused || tooLong,
            index: 1,
            label: Strings.feedbackFormMail,
            onPressed: () => unawaited(_mail(details)),
          ),
          const SizedBox(height: AppSpacing.xs),
          _Copyable(AppConfig.contactMail, style: _style(context)),
        ],
        if (!_sending && !_content.isEmpty) ...[
          const SizedBox(height: AppSpacing.m),
          PencilButton(
            key: const ValueKey('feedback-delete'),
            maxLines: null,
            primary: false,
            index: 3,
            label: Strings.feedbackFormDelete,
            onPressed: () => unawaited(_delete()),
          ),
        ],
        if (_deleted case final deleted?) ...[
          const SizedBox(height: AppSpacing.m),
          Semantics(
            liveRegion: true,
            child: Text(Strings.feedbackFormDeleted, style: _style(context)),
          ),
          const SizedBox(height: AppSpacing.s),
          PencilButton(
            key: const ValueKey('feedback-undo'),
            maxLines: null,
            primary: false,
            label: Strings.undo,
            onPressed: () => _undo(deleted),
          ),
        ],
        const SizedBox(height: AppSpacing.l),
        PencilButton(
          key: const ValueKey('feedback-privacy'),
          maxLines: null,
          primary: false,
          index: 2,
          label: Strings.feedbackFormPrivacy,
          onPressed: () => unawaited(_openPrivacy()),
        ),
        const SizedBox(height: AppSpacing.xs),
        _Copyable(AppConfig.privacyUrl, style: _style(context)),
      ],
    );
  }
}

/// Text that can be selected and copied. Not a [SelectableText]: that is a tap
/// target to a screen reader, and one line of it is too low for one.
class _Copyable extends StatelessWidget {
  const _Copyable(this.text, {required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) =>
      SelectionArea(child: Text(text, style: style));
}

/// A labelled text box on a paper strip. It grows with what is typed.
class _Field extends StatefulWidget {
  const _Field({
    super.key,
    required this.label,
    required this.controller,
    required this.onChanged,
    required this.readOnly,
    this.lines = 1,
    this.email = false,
    this.focusNode,
  });

  final String label;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final bool readOnly;
  final int lines;
  final bool email;

  /// Null: the box has its own.
  final FocusNode? focusNode;

  @override
  State<_Field> createState() => _FieldState();
}

class _FieldState extends State<_Field> {
  FocusNode? _own;
  FocusNode get _focus => widget.focusNode ?? (_own ??= FocusNode());

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    final ink = style.colors.ink;
    final email = widget.email;
    // One node: a screen reader says the label with the box.
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.label,
            style: pencilLabelStyle(
              context,
              AppTextSizes.body,
              ink,
              weight: AppFontWeights.title,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          ListenableBuilder(
            listenable: _focus,
            builder: (context, child) => CustomPaint(
              painter: FieldPainter(style, focused: _focus.hasFocus),
              child: child,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.m),
              child: TextField(
                controller: widget.controller,
                focusNode: _focus,
                onChanged: widget.onChanged,
                readOnly: widget.readOnly,
                minLines: widget.lines,
                maxLines: email ? 1 : null,
                keyboardType: email
                    ? TextInputType.emailAddress
                    : TextInputType.multiline,
                textInputAction: email ? TextInputAction.done : null,
                textCapitalization: email
                    ? TextCapitalization.none
                    : TextCapitalization.sentences,
                autocorrect: !email,
                autofillHints: email ? const [AutofillHints.email] : null,
                scrollPadding: const EdgeInsets.all(AppSpacing.xl),
                style: pencilLabelStyle(
                  context,
                  AppTextSizes.field,
                  ink,
                  weight: AppFontWeights.body,
                ),
                cursorColor: ink,
                decoration: const InputDecoration(
                  isCollapsed: true,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  // A 48 dp target with one line of text.
                  contentPadding: EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A box to tick with its sentence: the whole row is the target.
class _Tick extends StatelessWidget {
  const _Tick({
    super.key,
    required this.label,
    required this.value,
    required this.style,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final TextStyle style;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    return MergeSemantics(
      child: Semantics(
        checked: value,
        child: PencilPressable(
          onTap: onChanged,
          builder: (context, press, lift, focused) => ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.tap),
            child: Row(
              children: [
                Container(
                  width: AppSpacing.l,
                  height: AppSpacing.l,
                  decoration: BoxDecoration(
                    color: c.paper,
                    border: Border.all(color: c.ink, width: focused ? 3 : 2),
                    borderRadius: BorderRadius.circular(AppSpacing.xs),
                  ),
                  child: value
                      ? CustomPaint(painter: _CheckPainter(c.ink))
                      : null,
                ),
                const SizedBox(width: AppSpacing.s),
                Expanded(child: Text(label, style: style)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CheckPainter extends CustomPainter {
  _CheckPainter(this.ink);

  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.2, h * 0.52)
        ..lineTo(w * 0.42, h * 0.74)
        ..lineTo(w * 0.82, h * 0.24),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.14
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = ink,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter old) => old.ink != ink;
}
