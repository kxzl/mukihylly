// The notes of Home: one set of hosts, one note at a time, each once.
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/backup_status.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/motion/sticky_note_toast.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/widgets/anniversary_host.dart';
import 'package:mukihylly/ui/widgets/backup_reminder.dart';

import '../../helpers/fake_catalog.dart';

class _LockedStore extends CollectionStore {
  _LockedStore()
    : super(
        file: CollectionFile(() async => Directory.systemTemp),
        saveDelay: const Duration(days: 1),
      );

  @override
  bool get readOnly => true;
}

/// Ten mugs, never copied: the reminder is due.
CollectionStore _many() {
  final store = fakeCollection()
    ..value = CollectionState(
      loaded: true,
      entries: {
        'vd-1998-kettle': CollectionEntry(
          mark: Mark.owned,
          added: DateTime(2023, 12, 20),
        ),
        for (var i = 0; i < 10; i++)
          'mug-$i': CollectionEntry(mark: Mark.owned, added: DateTime(2026)),
      },
    );
  return store;
}

Future<void> pump(
  WidgetTester tester,
  CollectionStore store, {
  BackupStatus? status,
}) async {
  tester.view
    ..physicalSize = const Size(400, 800)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: sampleCatalog()),
      collection: store,
      backupStatus: status,
    ),
  );
}

CollectionStore locked() {
  final store = _LockedStore()..value = const CollectionState(loaded: true);
  addTearDown(store.dispose);
  return store;
}

/// Pumps half a second at a time, so timers and warm-built pages all run.
Future<void> run(WidgetTester tester, Duration time) async {
  for (var ms = 0; ms < time.inMilliseconds; ms += 500) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

void main() {
  final notice = find.text(Strings.collectionReadOnly);
  final reminder = find.text(Strings.remindNever(11));

  testWidgets('one set of hosts, also with all three pages built', (
    tester,
  ) async {
    await pump(tester, fakeCollection());
    await run(tester, const Duration(seconds: 8));
    expect(
      find.byType(BackupReminderHost, skipOffstage: false),
      findsOneWidget,
    );
    expect(find.byType(AnniversaryHost, skipOffstage: false), findsOneWidget);
  });

  testWidgets('unread mugs are said on a card, never on a slip', (
    tester,
  ) async {
    await pump(tester, locked());
    await run(tester, const Duration(seconds: 8));
    expect(notice, findsOneWidget);
    expect(find.byType(StickyNoteToast), findsNothing);
    expect(
      tester.getRect(notice).bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(BookTabs)).top),
    );
  });

  testWidgets('a note waits while another screen is over Home', (tester) async {
    await pump(tester, _many(), status: BackupStatus()..load());
    await tester.pump();
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.pushNamed(AppRoutes.about);
    await run(tester, const Duration(seconds: 8));
    expect(reminder, findsNothing);
    navigator.pop();
    await run(tester, const Duration(seconds: 5));
    expect(reminder, findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('it does not push away the "On this day" slip', (tester) async {
    AnniversaryHost.enabled = true;
    AnniversaryHost.now = () => DateTime(2026, 12, 20, 9);
    AnniversaryHost.reset();
    addTearDown(() {
      AnniversaryHost.enabled = null;
      AnniversaryHost.now = DateTime.now;
      AnniversaryHost.reset();
    });
    final slip = find.text(Strings.anniversaryMug(3, 'Kettle on the Stove'));
    await pump(tester, _many(), status: BackupStatus()..load());
    await run(tester, const Duration(seconds: 4));
    expect(slip, findsOneWidget);
    expect(reminder, findsNothing);
    await run(tester, const Duration(seconds: 8));
    expect(slip, findsNothing);
    expect(reminder, findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
