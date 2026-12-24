import 'dart:async';
import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/download_failure.dart';
import '../../data/phone_settings.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../icons/pencil_icons.dart';
import '../pencil/pencil.dart';
import '../pencil/pencil_geometry.dart';
import '../pencil/pencil_line.dart';
import '../screens/settings/setting_text.dart';
import '../ui_scale.dart';

/// What a failed download says, or null when the last one did not fail.
String? downloadProblem(DownloadFailure? failure) => switch (failure) {
  null => null,
  DownloadFailure.offline => Strings.scanOffline,
  DownloadFailure.noSpace => Strings.scanNoSpace,
  DownloadFailure.other => Strings.scanFailed,
};

/// True when a download of [bytes] may start: at once, unless the phone says
/// that the connection may cost money and the user then says no.
Future<bool> mayDownload(BuildContext context, int? bytes) async {
  if (!await isMeteredConnection()) return true;
  if (!context.mounted) return false;
  return showPencilConfirm(
    context,
    title: Strings.meteredTitle,
    message: bytes == null
        ? Strings.meteredAskNoSize
        : Strings.meteredAsk(Strings.fileSize(bytes)),
    confirmLabel: Strings.meteredYes,
    cancelLabel: Strings.meteredNo,
    // Money is lost: red is on the safe answer.
    loses: true,
  );
}

/// One download, wherever it is offered: a line and a button that gets it at
/// once, then the strip and Stop, then a tick. A screen reader is told the
/// start, half way, the end and a failure, not every percent.
class DownloadBlock extends StatefulWidget {
  const DownloadBlock({
    super.key,
    required this.id,
    required this.downloading,
    required this.percent,
    required this.onStop,
    this.line,
    this.problem,
    this.done,
    this.get,
    this.bytes,
    this.onGet,
    this.primary = false,
    this.meanwhile = true,
    this.wide = false,
    this.second,
  });

  /// Begins the keys of the two buttons: `$id-get` and `$id-stop`.
  final String id;
  final bool downloading;
  final int? percent;
  final VoidCallback onStop;

  /// What is said before the download, or null when the button says it all.
  final String? line;

  /// Why the last try failed; the button then says "Try again".
  final String? problem;

  /// Set when it is on the phone: the words beside the tick.
  final String? done;

  /// The words of the button, size included, or null when there is nothing to
  /// get.
  final String? get;

  /// The size named in the question of a connection that may cost money.
  final int? bytes;
  final VoidCallback? onGet;
  final bool primary;

  /// Says that the app can be used while it runs.
  final bool meanwhile;

  /// The buttons take the whole width.
  final bool wide;

  /// The "No thanks" of an offer, beside the first button.
  final Widget? second;

  @override
  State<DownloadBlock> createState() => _DownloadBlockState();
}

class _DownloadBlockState extends State<DownloadBlock> {
  /// A download ran while this was shown: what follows is news to say aloud.
  bool _ran = false;
  bool _asking = false;

  Future<void> _get() async {
    if (_asking) return;
    _asking = true;
    final onGet = widget.onGet;
    try {
      if (await mayDownload(context, widget.bytes)) onGet?.call();
    } finally {
      _asking = false;
    }
  }

  Widget _said(String words, Widget shown, {bool live = true}) => Semantics(
    container: true,
    liveRegion: live,
    label: words,
    child: ExcludeSemantics(child: shown),
  );

  @override
  Widget build(BuildContext context) {
    final downloading = widget.downloading;
    _ran |= downloading;
    final percent = widget.percent;
    final soft = settingState(context);
    final strong = settingError(context);
    final done = widget.done;
    final problem = downloading ? null : widget.problem;
    final line = done == null && problem == null ? widget.line : null;
    final get = widget.get;
    final buttons = [
      if (downloading)
        PencilButton(
          key: ValueKey('${widget.id}-stop'),
          label: Strings.downloadStop,
          primary: false,
          index: 1,
          maxLines: 3,
          onPressed: widget.onStop,
        )
      else ...[
        if (get != null)
          PencilButton(
            key: ValueKey('${widget.id}-get'),
            label: problem == null ? get : Strings.scanRetry,
            primary: widget.primary,
            maxLines: 4,
            onPressed: _get,
          ),
        ?widget.second,
      ],
    ];
    // Beside each other, so an offer stays low; large text needs the width.
    final beside =
        widget.second != null &&
        buttons.length == 2 &&
        !UiScale.isRoomy(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (downloading) ...[
          _said(
            percent != null && percent >= 50
                ? Strings.picturesDownloading(50)
                : Strings.picturesDownloadingNoSize,
            Text(
              percent == null
                  ? Strings.picturesDownloadingNoSize
                  : Strings.picturesDownloading(percent),
              style: strong,
            ),
          ),
          if (percent != null) ...[
            const SizedBox(height: AppSpacing.s),
            DownloadStrip(percent: percent),
          ],
          if (widget.meanwhile) ...[
            const SizedBox(height: AppSpacing.s),
            Text(Strings.downloadMeanwhile, style: soft),
          ],
        ],
        if (!downloading && done != null)
          _said(
            done,
            Row(
              children: [
                const PencilIcon(PencilGlyph.owned),
                const SizedBox(width: AppSpacing.s),
                Expanded(child: Text(done, style: strong)),
              ],
            ),
            live: _ran,
          ),
        if (problem != null) _said(problem, Text(problem, style: strong)),
        if (!downloading && line != null) Text(line, style: soft),
        if (buttons.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          if (beside)
            Row(
              spacing: AppSpacing.s,
              children: [
                Expanded(child: buttons.first),
                buttons.last,
              ],
            )
          else if (widget.wide || (widget.second != null))
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.s,
              children: buttons,
            )
          else
            Wrap(
              spacing: AppSpacing.s,
              runSpacing: AppSpacing.s,
              children: buttons,
            ),
        ],
      ],
    );
  }
}

/// How far a download is: a slip of paper hatched from the start as the file
/// comes in. The words and the number stand beside it.
class DownloadStrip extends StatelessWidget {
  const DownloadStrip({super.key, required this.percent});

  final int percent;

  static const double height = 22;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _StripPainter(context.pencil, percent)),
    ),
  );
}

class _StripPainter extends CustomPainter {
  _StripPainter(this.style, this.percent);

  final PencilStyle style;
  final int percent;

  @override
  void paint(Canvas canvas, Size size) {
    final c = style.colors;
    final slip = scissorRect(
      Rect.fromLTRB(1.5, 1.5, size.width - 1.5, size.height - 1.5),
      6,
      3,
      jitter: .5,
    );
    canvas.drawPath(polygonPath(slip), Paint()..color = c.card);
    final inner = Rect.fromLTRB(4.5, 4.5, size.width - 4.5, size.height - 4.5);
    final width = inner.width * percent / 100;
    if (width > 4) {
      final full = scissorRect(
        Rect.fromLTWH(inner.left, inner.top, width, inner.height),
        math.min(4, width / 2),
        5,
        jitter: .4,
      );
      canvas.drawPath(
        polygonPath(full),
        Paint()..color = style.clear ? c.ink : c.spruce.withValues(alpha: .55),
      );
      if (!style.clear) {
        pencilHatch(
          canvas,
          region: PencilRegion([full]),
          color: c.spruce,
          alpha: .9,
          spacing: 3.4,
          seed: 7,
        );
      }
    }
    pencilOutline(
      canvas,
      slip,
      c.ink,
      alpha: style.clear ? 1 : style.lineAlpha,
      secondAlpha: 0,
      width: PencilTokens.lineWidth * style.lineScale,
      seed: 4,
      amp: .4,
      twoPasses: false,
      gaps: false,
      minF: .8,
    );
  }

  @override
  bool shouldRepaint(_StripPainter old) =>
      old.percent != percent || old.style != style;
}
