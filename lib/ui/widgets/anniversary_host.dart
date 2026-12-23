import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../logic/easter_eggs.dart';
import '../../strings.dart';
import '../catalog_scope.dart';
import '../collection_scope.dart';
import '../motion/sticky_note_toast.dart';

/// Sits once in Home and, once a day, shows the "On this day" slip when a
/// mug came to the shelf on this day and month in an earlier year ("Three
/// years ago today, ... joined your shelf."). It reads the collection and
/// changes nothing in it.
///
/// It waits [delay] after the page appears (so the page stands up first and
/// never loses a tap to it), then shows the slip only when this page is the
/// one on top (no dialog, no other page over it) and no other slip is up. A
/// day is shown once per app run.
class AnniversaryHost extends StatefulWidget {
  const AnniversaryHost({super.key, required this.child});

  final Widget child;

  /// How long after the page appears the slip comes.
  static const Duration delay = Duration(milliseconds: 1200);

  /// How long the slip stays: long enough to read a sentence.
  static const Duration hold = Duration(milliseconds: 4000);

  /// The clock. A test sets it.
  static DateTime Function() now = DateTime.now;

  /// Off in widget tests (their binding is not the app's), on in the app,
  /// like the critters. A test that wants the slip sets it.
  static bool? enabled;

  static bool get _on =>
      enabled ?? WidgetsBinding.instance is WidgetsFlutterBinding;

  /// The day the slip was last shown in this app run, or null.
  static DateTime? _shownOn;

  /// Forgets that the slip was shown today. For tests.
  static void reset() => _shownOn = null;

  @override
  State<AnniversaryHost> createState() => _AnniversaryHostState();
}

class _AnniversaryHostState extends State<AnniversaryHost> {
  Timer? _timer;
  int _tries = 0;

  @override
  void initState() {
    super.initState();
    if (AnniversaryHost._on) {
      _timer = Timer(AnniversaryHost.delay, _show);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _show() {
    if (!mounted) return;
    // A page under another page or a dialog stays quiet.
    if (ModalRoute.of(context)?.isCurrent == false) return;
    final collection = CollectionScope.storeOf(context).value;
    final catalog = CatalogScope.of(context).catalog;
    if (!collection.loaded || catalog == null) {
      // The catalog may still be coming: look again a few times.
      if (++_tries < 5) _timer = Timer(AnniversaryHost.delay, _show);
      return;
    }
    final now = AnniversaryHost.now();
    final today = DateTime(now.year, now.month, now.day);
    if (AnniversaryHost._shownOn == today) return;
    if (StickyNoteToast.isShowing(context)) return;
    final byId = {for (final mug in catalog.mugs) mug.id: mug};
    final found = findAnniversary(
      today: today,
      entries: collection.entries,
      known: byId.containsKey,
    );
    if (found == null) return;
    AnniversaryHost._shownOn = today;
    final message = found.mugs > 1
        ? Strings.anniversaryGroup(found.years, found.mugs)
        : Strings.anniversaryMug(found.years, byId[found.mugId]!.localName);
    StickyNoteToast.show(
      context,
      message: message,
      joints: found.mugs > 1 ? null : byId[found.mugId]!.nameJoints,
      hold: AnniversaryHost.hold,
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
