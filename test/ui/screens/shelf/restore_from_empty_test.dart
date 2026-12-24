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
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';

import '../../../helpers/bundled_fonts.dart';
import '../../../helpers/fake_catalog.dart';

final _day = DateTime(2026, 12, 22, 10, 4);
final _until = DateTime(2027, 1, 21, 10, 4);

Map<String, CollectionEntry> _wishes(int n) => {
  for (var i = 0; i < n; i++)
    'w$i': CollectionEntry(mark: Mark.wishlist, added: DateTime(2026)),
};

/// A store and a service that swap collections in memory.
class _Store extends CollectionStore {
  _Store(Map<String, CollectionEntry> entries)
    : super(
        file: CollectionFile(() async => Directory.systemTemp),
        saveDelay: const Duration(days: 1),
      ) {
    value = CollectionState(
      entries: entries,
      settings: const AppSettings(language: 'en'),
      loaded: true,
    );
  }

  List<SetAsideCollection> kept = [];
  int swaps = 0;

  SetAsideCollection swap(
    Map<String, CollectionEntry> next, {
    bool byUndo = false,
  }) {
    final old = SetAsideCollection(
      File('kept${swaps++}'),
      value,
      _day,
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

  @override
  Future<File?> Function() get pickFile =>
      () async => File('x.mkh');

  @override
  Future<BackupPreview> inspect(File file) async =>
      const BackupPreview(path: 'x.mkh', mugs: 145, owned: 145, photos: 112);

  @override
  Future<SetAsideCollection> apply(BackupPreview preview) async {
    final old = mugs.swap({
      for (final m in sampleCatalog().mugs.take(3))
        m.id: CollectionEntry(mark: Mark.owned, added: DateTime(2026)),
    });
    // As the real one: the photo repair after the swap takes real time.
    await Future<void>.delayed(const Duration(seconds: 1));
    return old;
  }

  @override
  Future<void> Function(File file) get discardPicked => (_) async {};

  @override
  Future<void> restoreSetAside(SetAsideCollection aside) async {
    mugs.kept = [...mugs.kept]..remove(aside);
    mugs.swap(aside.state.entries, byUndo: !aside.byUndo);
  }
}

void main() {
  setUpAll(loadBundledFonts);

  for (final wishes in [0, 3]) {
    testWidgets('empty My mugs, bring a copy back, wishes=$wishes', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(360, 740)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final store = _Store(_wishes(wishes));
      addTearDown(store.dispose);
      final service = _Service(store);
      final known = BackupStatus()..setUnreadNotice(true);
      addTearDown(known.dispose);
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: sampleCatalog()),
          collection: store,
          backup: service,
          backupStatus: known,
          autoCopy: AutoCopyService(backup: service, status: known),
        ),
      );
      await tester.pumpAndSettle();
      final button = find.byKey(const ValueKey('empty-bring-back'));
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(
        find.text(wishes == 0 ? Strings.switchBackYes : Strings.importReplace),
      );
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump(const Duration(milliseconds: 20));
      expect(button, findsNothing, reason: 'the empty page is gone by now');
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(store.value.ownedCount, 3);
      expect(
        find.text(Strings.importDoneTitle),
        wishes == 0 ? findsNothing : findsOneWidget,
        reason: 'the question with Undo, when a wishlist was replaced',
      );
      expect(
        find.text(Strings.importDone(145, 112)),
        wishes == 0 ? findsOneWidget : findsAny,
      );
      expect(known.unreadNotice, isFalse);
    });
  }
}
