import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/backup_service.dart';
import 'package:mukihylly/data/backup_status.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/motion/sticky_note_toast.dart';
import 'package:mukihylly/ui/widgets/backup_reminder.dart';

import '../../helpers/answers.dart';
import '../../helpers/fake_catalog.dart';
import '../../helpers/wait_for.dart';

/// A store whose start went as scripted, with no disk work.
class _Store extends CollectionStore {
  _Store({this.bad = true, this.locked = false, this.aside})
    : super(
        file: CollectionFile(() async => Directory.systemTemp),
        saveDelay: const Duration(days: 1),
      ) {
    value = const CollectionState(loaded: true);
  }

  final bool bad;
  final bool locked;
  SetAsideCollection? aside;
  int restores = 0;

  @override
  bool get keptBadFile => bad;

  @override
  bool get readOnly => locked;

  @override
  Future<SetAsideCollection?> newestSetAside() async => aside;

  @override
  Future<SetAsideCollection?> lastSetAside() async => aside;

  @override
  Future<List<SetAsideCollection>> undoable() async => const [];

  @override
  Future<void> restoreSetAside(SetAsideCollection a) async {
    restores++;
    value = CollectionState(entries: a.state.entries, loaded: true);
    aside = null;
  }
}

Map<String, CollectionEntry> _mugs() => {
  for (final m in sampleCatalog().mugs.take(2))
    m.id: CollectionEntry(mark: Mark.owned, added: DateTime(2026)),
};

SetAsideCollection _aside() => SetAsideCollection(
  File('unused'),
  CollectionState(entries: _mugs(), loaded: true),
  DateTime(2026, 12, 15),
);

Finder get _card => find.byKey(const ValueKey('unread-card'));
Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _pump(
  WidgetTester tester,
  _Store store,
  BackupStatus status, {
  Size size = const Size(360, 1600),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(store.dispose);
  final documents = Directory.systemTemp.createTempSync('unread_card');
  addTearDown(() => documents.deleteSync(recursive: true));
  // A new app each time, as after a restart.
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    MukihyllyApp(
      key: UniqueKey(),
      repository: fakeRepository(catalog: sampleCatalog()),
      collection: store,
      backupStatus: status,
      backup: BackupService(
        store: store,
        documents: () async => documents,
        temp: () async => documents,
      ),
    ),
  );
  await tester.pump(BackupReminderHost.defaultDelay);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('it is a card, not a slip, and stays', (tester) async {
    final status = BackupStatus();
    await _pump(tester, _Store(), status);
    expect(find.text(Strings.unreadCardBody), findsOneWidget);
    expect(find.byType(StickyNoteToast), findsNothing);
    await tester.pump(const Duration(minutes: 5));
    expect(_card, findsOneWidget);
    expect(status.unreadNotice, isTrue);
  });

  for (final size in [UiSize.normal, UiSize.extraLarge]) {
    testWidgets('it stands above the first buttons and covers none: $size', (
      tester,
    ) async {
      addTearDown(() => L10n.setLanguage('en'));
      final store = _Store()
        ..value = CollectionState(
          settings: AppSettings(uiSize: size, language: 'fi'),
          loaded: true,
        );
      await _pump(tester, store, BackupStatus());
      final card = tester.getRect(_card);
      for (final key in ['empty-camera', 'empty-name']) {
        expect(card.bottom, lessThan(tester.getRect(_key(key)).top + 0.5));
        expect(_key(key).hitTestable(), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('it stands over a shelf that has mugs', (tester) async {
    final store = _Store()
      ..value = CollectionState(entries: _mugs(), loaded: true);
    await _pump(tester, store, BackupStatus());
    expect(_card, findsOneWidget);
    expect(
      tester.getRect(_card).bottom,
      lessThan(tester.getRect(_key(sampleCatalog().mugs.first.id)).top),
    );
  });

  testWidgets('it comes back after a restart until it is put away, which '
      'deletes nothing', (tester) async {
    final status = BackupStatus();
    await _pump(tester, _Store(aside: _aside()), status);
    // The next start finds no bad file any more.
    final later = _Store(bad: false, aside: _aside());
    await _pump(tester, later, status);
    expect(_card, findsOneWidget);
    await tester.tap(_key('unread-hide'));
    await tester.pumpAndSettle();
    expect(_card, findsNothing);
    expect(later.restores, 0);
    expect(later.aside, isNotNull);
    await _pump(tester, _Store(bad: false, aside: _aside()), status);
    expect(_card, findsNothing);
  });

  testWidgets('its button brings the mugs back, after asking', (tester) async {
    final status = BackupStatus();
    final store = _Store(aside: _aside());
    await _pump(tester, store, status);
    expect(find.text(Strings.restoreAsideTitle), findsOneWidget);
    await tester.tap(_key('unread-back'));
    await tester.pumpAndSettle();
    expect(find.text(Strings.restoreAsideBody(2)), findsOneWidget);
    // No mug is here to lose: red is on the main action.
    expectAnswers(
      tester,
      red: Strings.importReplace,
      white: Strings.importCancel,
      no: Strings.importCancel,
    );
    await tester.tap(find.text(Strings.importCancel));
    await tester.pumpAndSettle();
    expect(_card, findsOneWidget);
    await tester.tap(_key('unread-back'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Strings.importReplace));
    // The service looks at real files before it asks the store.
    await pumpUntil(tester, () => store.restores == 1);
    await tester.pumpAndSettle();
    expect(store.value.entries.length, 2);
    expect(_card, findsNothing);
    expect(status.unreadNotice, isFalse);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('with nothing readable kept aside it offers a saved copy', (
    tester,
  ) async {
    await _pump(tester, _Store(), BackupStatus());
    expect(
      find.descendant(
        of: _key('unread-back'),
        matching: find.text(Strings.importTitle),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a session that saves nothing says so, and can be put away', (
    tester,
  ) async {
    final status = BackupStatus();
    await _pump(tester, _Store(bad: false, locked: true), status);
    expect(find.text(Strings.collectionReadOnly), findsOneWidget);
    expect(_key('unread-back'), findsNothing);
    await tester.tap(_key('unread-hide'));
    await tester.pumpAndSettle();
    expect(_card, findsNothing);
    expect(status.unreadNotice, isFalse);
  });

  test('the notice is written with what is known about copies', () async {
    final dir = Directory.systemTemp.createTempSync('unread_status');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/${BackupStatus.fileName}');
    Future<BackupStatus> start() async {
      final status = BackupStatus(file: file);
      await status.load();
      return status;
    }

    var status = await start();
    status.setUnreadNotice(true);
    await status.save();
    status = await start();
    expect(status.unreadNotice, isTrue);
    status.setUnreadNotice(false);
    await status.save();
    expect((await start()).unreadNotice, isFalse);
  });
}
