// The notes of Home: one set of hosts, one note at a time, each once.
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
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

Future<void> pump(WidgetTester tester, CollectionStore store) async {
  tester.view
    ..physicalSize = const Size(400, 800)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: sampleCatalog()),
      collection: store,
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

  testWidgets('the locked notice comes once and stands above the tabs', (
    tester,
  ) async {
    await pump(tester, locked());
    await run(tester, const Duration(seconds: 4));
    expect(notice, findsOneWidget);
    expect(
      tester.getRect(find.byType(StickyNoteToast)).bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(BookTabs)).top),
    );
    await run(tester, BackupReminderHost.noticeHold);
    await run(tester, const Duration(seconds: 2));
    expect(notice, findsNothing);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(seconds: 1));
      expect(notice, findsNothing);
    }
  });

  testWidgets('it waits while another screen is over Home', (tester) async {
    await pump(tester, locked());
    await tester.pump();
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.pushNamed(AppRoutes.about);
    await run(tester, const Duration(seconds: 8));
    expect(notice, findsNothing);
    navigator.pop();
    await run(tester, const Duration(seconds: 5));
    expect(notice, findsOneWidget);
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
    final store = _LockedStore()
      ..value = CollectionState(
        loaded: true,
        entries: {
          'vd-1998-kettle': CollectionEntry(
            mark: Mark.owned,
            added: DateTime(2023, 12, 20),
          ),
        },
      );
    addTearDown(store.dispose);
    final slip = find.text(Strings.anniversaryMug(3, 'Kettle on the Stove'));
    await pump(tester, store);
    await run(tester, const Duration(seconds: 4));
    expect(slip, findsOneWidget);
    expect(notice, findsNothing);
    await run(tester, const Duration(seconds: 8));
    expect(slip, findsNothing);
    expect(notice, findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
