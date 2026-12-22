import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/backup_service.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';

import '../../../helpers/bundled_fonts.dart';
import '../../../helpers/fake_catalog.dart';

final _day = DateTime(2026, 12, 22);
final _until = DateTime(2027, 1, 21);

Map<String, CollectionEntry> _mugs(int n) => {
  for (var i = 0; i < n; i++)
    'm$i': CollectionEntry(mark: Mark.owned, added: DateTime(2026)),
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

  @override
  bool get readOnly => locked;

  SetAsideCollection swap(Map<String, CollectionEntry> next) {
    final old = SetAsideCollection(
      File('kept${swaps++}'),
      value,
      _day,
      until: _until,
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
    mugs.swap(aside.state.entries);
  }
}

Future<(_Store, _Service)> _open(
  WidgetTester tester, {
  String language = 'en',
  int mugs = 52,
  void Function(_Store store)? before,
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
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: sampleCatalog()),
      collection: store,
      backup: service,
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
      await _tap(tester, Strings.importReplace);

      // It says what happened, and waits.
      expect(find.text(Strings.importDone(145, 112)), findsOneWidget);
      expect(find.text(Strings.importUndoKept(_until)), findsOneWidget);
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
      await _tap(tester, Strings.undoRestoreTitle);
      _onScreen(tester, Strings.importCancel);
      await tester.tap(_onScreen(tester, Strings.undo));
      await tester.pumpAndSettle();
      expect(store.value.entries, hasLength(145));
      expect(tester.takeException(), isNull);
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
    // Only an answer closes it.
    await tester.tapAt(const Offset(2, 2));
    await tester.pumpAndSettle();
    expect(find.text(Strings.importDoneTitle), findsOneWidget);
    await tester.tap(find.text(Strings.importKeep));
    await tester.pumpAndSettle();
    handle.dispose();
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
    await tester.tap(find.text(Strings.importCancel));
    await tester.pumpAndSettle();
    expect(store.value.entries, hasLength(145));
  });

  testWidgets('an empty phone gets no Undo: there is nothing to undo', (
    tester,
  ) async {
    await _open(tester, mugs: 0);
    await _tap(tester, Strings.importTitle);
    await _tap(tester, Strings.importReplace);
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
}
