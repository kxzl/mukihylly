import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/backup_service.dart';
import 'package:mukihylly/data/backup_status.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/folder_copy.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';

import '../../../helpers/answers.dart';
import '../../../helpers/bundled_fonts.dart';
import '../../../helpers/fake_catalog.dart';

final _day = DateTime(2026, 12, 22, 10, 4);
final _until = DateTime(2027, 1, 21, 10, 4);

Map<String, CollectionEntry> _mugs(int n) => {
  for (var i = 0; i < n; i++)
    'm$i': CollectionEntry(mark: Mark.owned, added: DateTime(2026)),
};

Map<String, CollectionEntry> _wishes(int n) => {
  for (var i = 0; i < n; i++)
    'w$i': CollectionEntry(mark: Mark.wishlist, added: DateTime(2026)),
};

/// A store and a service that swap collections in memory.
class _Store extends CollectionStore {
  _Store({int mugs = 52, String language = 'en'})
    : super(
        file: CollectionFile(() async => Directory.systemTemp),
        saveDelay: const Duration(days: 1),
      ) {
    value = CollectionState(
      entries: _mugs(mugs),
      settings: AppSettings(language: language, uiSize: UiSize.extraLarge),
      loaded: true,
    );
  }

  List<SetAsideCollection> kept = [];
  bool locked = false;
  int swaps = 0;
  DateTime at = _day;

  @override
  bool get readOnly => locked;

  SetAsideCollection swap(
    Map<String, CollectionEntry> next, {
    bool byUndo = false,
  }) {
    final old = SetAsideCollection(
      File('kept${swaps++}'),
      value,
      at,
      until: _until,
      byUndo: byUndo,
    );
    value = CollectionState(
      entries: next,
      settings: value.settings,
      loaded: true,
    );
    kept = [old, ...kept];
    return old;
  }

  @override
  Future<SetAsideCollection?> newestSetAside() async => null;

  @override
  Future<List<SetAsideCollection>> undoable() async => kept;
}

class _Service extends BackupService {
  _Service(this.mugs)
    : super(
        store: mugs,
        documents: () async => Directory.systemTemp,
        temp: () async => Directory.systemTemp,
      );

  final _Store mugs;
  Object? undoError;

  @override
  Future<File?> Function() get pickFile =>
      () async => File('x.mkh');

  @override
  Future<BackupPreview> inspect(File file) async =>
      const BackupPreview(path: 'x.mkh', mugs: 145, owned: 145, photos: 112);

  @override
  Future<SetAsideCollection> apply(BackupPreview preview) async =>
      mugs.swap(_mugs(145));

  @override
  Future<void> restoreSetAside(SetAsideCollection aside) async {
    if (undoError != null) throw undoError!;
    mugs.kept = [...mugs.kept]..remove(aside);
    mugs.swap(aside.state.entries, byUndo: !aside.byUndo);
  }
}

/// An automatic copy that says when it runs.
class _Copy extends AutoCopyService {
  _Copy({required super.backup, required super.status});

  bool busy = false;

  @override
  bool get running => busy;
}

late _Copy _copy;

Future<(_Store, _Service)> _open(
  WidgetTester tester, {
  String language = 'en',
  int mugs = 52,
  void Function(_Store store)? before,
  BackupStatus? status,
}) async {
  tester.view
    ..physicalSize = const Size(360, 740)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(() => L10n.setLanguage('en'));
  final store = _Store(mugs: mugs, language: language);
  addTearDown(store.dispose);
  before?.call(store);
  final service = _Service(store);
  final known = status ?? BackupStatus();
  addTearDown(known.dispose);
  _copy = _Copy(backup: service, status: known);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: sampleCatalog()),
      collection: store,
      backup: service,
      backupStatus: known,
      autoCopy: _copy,
    ),
  );
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .pushNamed(AppRoutes.safe);
  await tester.pumpAndSettle();
  return (store, service);
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.scrollUntilVisible(
    find.text(text),
    120,
    scrollable: find.byType(Scrollable).last,
  );
  await tester.ensureVisible(find.text(text));
  await tester.pumpAndSettle();
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

/// A button of the open note, whole on the screen without scrolling.
Finder _onScreen(WidgetTester tester, String label) {
  final button = find.widgetWithText(PencilButton, label);
  final box = tester.getRect(button);
  expect(box.top, greaterThanOrEqualTo(0), reason: label);
  expect(box.bottom, lessThanOrEqualTo(740), reason: label);
  expect(box.height, greaterThanOrEqualTo(48), reason: label);
  return button;
}

void main() {
  setUpAll(loadBundledFonts);

  for (final language in ['en', 'nb', 'fi', 'sv']) {
    testWidgets('bring a copy back, undo, switch back: $language', (
      tester,
    ) async {
      final (store, _) = await _open(tester, language: language);

      await _tap(tester, Strings.importTitle);
      expect(find.text(Strings.importConfirmBody), findsOneWidget);
      expectAnswers(
        tester,
        red: Strings.importCancel,
        white: Strings.importReplace,
        no: Strings.importCancel,
      );
      await _tap(tester, Strings.importReplace);

      // It says what happened, and waits.
      expect(find.text(Strings.importDone(145, 112)), findsOneWidget);
      expect(find.text(Strings.importUndoKept(_until)), findsOneWidget);
      expectAnswers(
        tester,
        red: Strings.importKeep,
        white: Strings.undo,
        no: Strings.importKeep,
      );
      _onScreen(tester, Strings.importKeep);
      await tester.pump(const Duration(hours: 1));
      await tester.tap(_onScreen(tester, Strings.undo));
      await tester.pumpAndSettle();
      expect(store.value.entries, hasLength(52));
      expect(find.text(Strings.undoRestoreDone), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 10));

      // The row leads back to the mugs from the copy.
      final state = Strings.undoRestoreState(_day, 145, _until);
      await tester.scrollUntilVisible(
        find.text(state),
        120,
        scrollable: find.byType(Scrollable).last,
      );
      await _tap(tester, Strings.switchBackTitle);
      expectAnswers(
        tester,
        red: Strings.importCancel,
        white: Strings.switchBackYes,
        no: Strings.importCancel,
      );
      _onScreen(tester, Strings.importCancel);
      await tester.tap(_onScreen(tester, Strings.switchBackYes));
      await tester.pumpAndSettle();
      expect(store.value.entries, hasLength(145));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });
  }

  for (final language in ['en', 'nb', 'fi', 'sv']) {
    testWidgets('two kept collections of one day look different: $language', (
      tester,
    ) async {
      await _open(
        tester,
        language: language,
        before: (store) {
          store.at = _day;
          store.swap(_mugs(52));
          store.at = _day.add(const Duration(hours: 3));
          store.swap(_mugs(52));
          store.at = _day.add(const Duration(hours: 5));
          store.swap(_mugs(52), byUndo: true);
        },
      );
      await tester.scrollUntilVisible(
        find.text(Strings.switchBackTitle),
        120,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text(Strings.switchBackTitle), findsOneWidget);
      expect(find.text(Strings.undoRestoreTitle), findsNWidgets(2));
      final states = {
        for (final h in [0, 3, 5])
          Strings.undoRestoreState(_day.add(Duration(hours: h)), 52, _until),
      };
      expect(states, hasLength(3));
      for (final state in states) {
        expect(find.text(state), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('Undo while a copy is saved: the note waits: $language', (
      tester,
    ) async {
      final (store, _) = await _open(tester, language: language);
      await _tap(tester, Strings.importTitle);
      await _tap(tester, Strings.importReplace);
      _copy.busy = true;
      await tester.tap(find.widgetWithText(PencilButton, Strings.undo));
      await tester.pumpAndSettle();
      expect(find.text(Strings.importDoneTitle), findsOneWidget);
      expect(find.text(Strings.copyBusy), findsOneWidget);
      expect(store.value.entries, hasLength(145));
      _onScreen(tester, Strings.importKeep);

      _copy.busy = false;
      await tester.tap(_onScreen(tester, Strings.undo));
      await tester.pumpAndSettle();
      expect(find.text(Strings.importDoneTitle), findsNothing);
      expect(store.value.entries, hasLength(52));
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });

    testWidgets('the question on an empty phone: $language', (tester) async {
      await _open(tester, language: language, mugs: 0);
      await _tap(tester, Strings.importTitle);
      expect(find.text(Strings.importConfirmEmpty), findsOneWidget);
      // No mug is lost here: red is on the main action.
      expectAnswers(
        tester,
        red: Strings.switchBackYes,
        white: Strings.importCancel,
        no: Strings.importCancel,
      );
      _onScreen(tester, Strings.importCancel);
      _onScreen(tester, Strings.switchBackYes);
      expect(tester.takeException(), isNull);
    });
  }

  for (final (unread, answer, after) in [
    (true, 'keep', false),
    (true, 'undo', true),
    (true, 'undo fails', false),
    (false, 'undo', false),
  ]) {
    testWidgets('unread notice $unread, $answer: cleared while the note is '
        'open, $after after', (tester) async {
      final status = BackupStatus()..setUnreadNotice(unread);
      final (_, service) = await _open(tester, status: status);
      await _tap(tester, Strings.importTitle);
      await _tap(tester, Strings.importReplace);
      // Killed here, the next start shows no card over the restored mugs.
      expect(find.text(Strings.importDoneTitle), findsOneWidget);
      expect(status.unreadNotice, isFalse);
      if (answer == 'undo fails') {
        service.undoError = const FileSystemException('write');
      }
      await tester.tap(
        find.widgetWithText(
          PencilButton,
          answer == 'keep' ? Strings.importKeep : Strings.undo,
        ),
      );
      await tester.pumpAndSettle();
      expect(status.unreadNotice, after);
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });
  }

  testWidgets('the note is one a screen reader reads and can answer', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _open(tester);
    await _tap(tester, Strings.importTitle);
    await _tap(tester, Strings.importReplace);

    expect(find.bySemanticsLabel(Strings.importDoneTitle), findsWidgets);
    expect(
      tester.getSemantics(find.widgetWithText(PencilButton, Strings.undo)),
      isSemantics(isButton: true, label: Strings.undo, hasTapAction: true),
    );
    // It has no clock.
    await tester.pump(const Duration(hours: 1));
    expect(find.text(Strings.importDoneTitle), findsOneWidget);
    await tester.tap(find.text(Strings.importKeep));
    await tester.pumpAndSettle();
    handle.dispose();
  });

  testWidgets('Back and a tap outside keep the mugs of the copy; the Undo '
      'waits on the page', (tester) async {
    for (final keep in [
      () => tester.tapAt(const Offset(2, 2)),
      () => tester.binding.handlePopRoute(),
    ]) {
      final (store, _) = await _open(tester);
      await _tap(tester, Strings.importTitle);
      await _tap(tester, Strings.importReplace);
      expect(find.text(Strings.importDoneTitle), findsOneWidget);
      await keep();
      await tester.pumpAndSettle();
      expect(find.text(Strings.importDoneTitle), findsNothing);
      expect(store.value.entries, hasLength(145));
      await tester.scrollUntilVisible(
        find.text(Strings.undoRestoreTitle),
        120,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text(Strings.undoRestoreTitle), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 10));
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('Undo in Settings asks first, and Cancel changes nothing', (
    tester,
  ) async {
    final (store, _) = await _open(
      tester,
      before: (store) => store.swap(_mugs(145)),
    );
    await _tap(tester, Strings.undoRestoreTitle);
    // It says what happens to changes made since.
    expect(find.textContaining('with your changes'), findsOneWidget);
    expectAnswers(
      tester,
      red: Strings.importCancel,
      white: Strings.undo,
      no: Strings.importCancel,
    );
    await tester.tap(find.text(Strings.importCancel));
    await tester.pumpAndSettle();
    expect(store.value.entries, hasLength(145));
  });

  testWidgets('an empty phone gets no Undo: there is nothing to undo', (
    tester,
  ) async {
    await _open(tester, mugs: 0);
    await _tap(tester, Strings.importTitle);
    // The question promises none either.
    expect(find.text(Strings.importConfirmEmpty), findsOneWidget);
    expect(find.text(Strings.importConfirmBody), findsNothing);
    await _tap(tester, Strings.switchBackYes);
    expect(find.text(Strings.importDone(145, 112)), findsOneWidget);
    expect(find.text(Strings.undo), findsNothing);
    await tester.pumpAndSettle(const Duration(seconds: 10));
  });

  testWidgets('a full phone and a locked session say so', (tester) async {
    final (store, service) = await _open(
      tester,
      before: (store) => store.swap(_mugs(145)),
    );
    service.undoError = const FileSystemException(
      'write',
      '',
      OSError('No space left on device', 28),
    );
    await _tap(tester, Strings.undoRestoreTitle);
    await tester.tap(find.text(Strings.undo));
    await tester.pumpAndSettle();
    expect(find.text(Strings.phoneFull), findsOneWidget);
    expect(store.value.entries, hasLength(145));
    await tester.pumpAndSettle(const Duration(seconds: 10));

    store.locked = true;
    await _tap(tester, Strings.undoRestoreTitle);
    await tester.tap(find.text(Strings.undo));
    await tester.pumpAndSettle();
    expect(find.text(Strings.collectionReadOnly), findsWidgets);
    expect(store.value.entries, hasLength(145));
    await tester.pumpAndSettle(const Duration(seconds: 10));
  });

  // Owned mugs are counted, and the wishlist is named apart.
  for (final (language, held) in [
    (
      'en',
      [
        '1 mug',
        '9 mugs',
        '9 mugs, 3 on the wishlist',
        '3 mugs on the wishlist',
      ],
    ),
    (
      'nb',
      ['1 krus', '9 krus', '9 krus, 3 på ønskelisten', '3 krus på ønskelisten'],
    ),
    (
      'fi',
      [
        '1 muki',
        '9 mukia',
        '9 mukia, toivelistalla 3',
        'toivelistalla 3 mukia',
      ],
    ),
    (
      'sv',
      [
        '1 mugg',
        '9 muggar',
        '9 muggar, 3 på önskelistan',
        '3 muggar på önskelistan',
      ],
    ),
  ]) {
    for (final (i, (owned, wanted)) in [
      (1, 0),
      (9, 0),
      (9, 3),
      (0, 3),
    ].indexed) {
      testWidgets('the undo row and question count $owned owned, $wanted '
          'wanted: $language', (tester) async {
        await _open(
          tester,
          language: language,
          before: (store) {
            store.value = CollectionState(
              entries: {..._mugs(owned), ..._wishes(wanted)},
              settings: store.value.settings,
              loaded: true,
            );
            store.swap(_mugs(2));
          },
        );
        final state = Strings.undoRestoreState(
          _day,
          owned,
          _until,
          wanted: wanted,
        );
        expect(state, contains(' (${held[i]}). '));
        await tester.scrollUntilVisible(
          find.text(state),
          120,
          scrollable: find.byType(Scrollable).last,
        );
        await _tap(tester, Strings.undoRestoreTitle);
        // The question says the day it is asked, so only its start is fixed.
        expect(find.textContaining(' (${held[i]}). '), findsNWidgets(2));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
