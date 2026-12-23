import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/backup_service.dart';
import 'package:mukihylly/data/backup_size.dart';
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
import 'package:mukihylly/ui/screens/settings/note_row.dart';
import 'package:mukihylly/ui/screens/settings/pages.dart';

import '../../../helpers/answers.dart';
import '../../../helpers/bundled_fonts.dart';
import '../../../helpers/fake_catalog.dart';

final _day = DateTime(2026, 12, 22, 10, 4);

Map<String, CollectionEntry> _mugs(int owned, [int wanted = 0]) => {
  for (var i = 0; i < owned; i++)
    'm$i': CollectionEntry(mark: Mark.owned, added: DateTime(2026)),
  for (var i = 0; i < wanted; i++)
    'w$i': CollectionEntry(mark: Mark.wishlist, added: DateTime(2026)),
};

/// A store with kept collections in memory.
class _Store extends CollectionStore {
  _Store(String language)
    : super(
        file: CollectionFile(() async => Directory.systemTemp),
        saveDelay: const Duration(days: 1),
      ) {
    value = CollectionState(
      entries: _mugs(49),
      settings: AppSettings(language: language, uiSize: UiSize.extraLarge),
      loaded: true,
    );
  }

  List<SetAsideCollection> kept = [];
  bool locked = false;

  @override
  bool get readOnly => locked;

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
  final List<SetAsideCollection> deleted = [];
  bool fails = false;

  @override
  Future<void> deleteKept(SetAsideCollection aside) async {
    if (fails) throw const FileSystemException('no');
    deleted.add(aside);
    mugs.kept = [...mugs.kept]..remove(aside);
  }
}

class _Copy extends AutoCopyService {
  _Copy({required super.backup, required super.status});

  bool busy = false;

  @override
  bool get running => busy;
}

SetAsideCollection _aside({
  int owned = 52,
  int wanted = 0,
  bool deletable = true,
  bool byUndo = false,
}) => SetAsideCollection(
  File('kept$owned$byUndo'),
  CollectionState(entries: _mugs(owned, wanted), loaded: true),
  _day,
  until: _day.add(CollectionFile.undoKept),
  byUndo: byUndo,
  deletable: deletable,
);

class _Page {
  _Page(this.store, this.service, this.copy, this.shot);

  final _Store store;
  final _Service service;
  final _Copy copy;
  final GlobalKey shot;
  int measured = 0;
}

/// "Keep my mugs safe" at Extra large, on a phone [width] dp wide with its own
/// font at [font].
Future<_Page> _open(
  WidgetTester tester,
  List<SetAsideCollection> kept, {
  String language = 'en',
  double width = 360,
  double height = 740,
  double font = 1,
}) async {
  tester.view
    ..physicalSize = Size(width, height)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = font;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  addTearDown(() => L10n.setLanguage('en'));
  final store = _Store(language)..kept = kept;
  addTearDown(store.dispose);
  final service = _Service(store);
  final status = BackupStatus();
  addTearDown(status.dispose);
  final page = _Page(
    store,
    service,
    _Copy(backup: service, status: status),
    GlobalKey(),
  );
  await tester.pumpWidget(
    RepaintBoundary(
      key: page.shot,
      child: MukihyllyApp(
        repository: fakeRepository(catalog: sampleCatalog()),
        collection: store,
        backup: service,
        autoCopy: page.copy,
        measureBackupSize: () async {
          page.measured++;
          return BackupSize.empty;
        },
      ),
    ),
  );
  unawaited(
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushNamed(AppRoutes.safe),
  );
  await tester.pumpAndSettle();
  return page;
}

Finder get _delete => find.widgetWithText(PencilButton, Strings.deleteKept);
Finder get _keep => find.widgetWithText(PencilButton, Strings.importKeep);

/// The delete button of the open question, not the one of the row under it.
Finder get _yes =>
    find.descendant(of: find.byType(PencilNoteDialog), matching: _delete);

Future<void> _show(WidgetTester tester, Finder what) async {
  await tester.scrollUntilVisible(
    what,
    120,
    scrollable: find.byType(Scrollable).last,
  );
  await tester.ensureVisible(what);
  await tester.pumpAndSettle();
}

Future<void> _ask(WidgetTester tester) async {
  await _show(tester, _delete);
  await tester.tap(_delete);
  await tester.pumpAndSettle();
}

/// All of [text] is drawn, inside a screen [width] dp wide.
void _whole(WidgetTester tester, Finder text, double width) {
  final p = tester.renderObject<RenderParagraph>(
    find.descendant(of: text, matching: find.byType(RichText)),
  );
  expect(p.didExceedMaxLines, isFalse);
  final box = tester.getRect(text);
  expect(box.left, greaterThanOrEqualTo(0));
  expect(box.right, lessThanOrEqualTo(width));
}

void main() {
  setUpAll(loadBundledFonts);

  for (final language in ['en', 'nb', 'fi', 'sv']) {
    for (final (owned, wanted) in [(1, 0), (52, 0), (9, 3), (0, 3)]) {
      testWidgets('the row and the question read whole at 320 dp and font 2.0, '
          '$owned owned, $wanted wanted: $language', (tester) async {
        final page = await _open(
          tester,
          [_aside(owned: owned, wanted: wanted)],
          language: language,
          width: 320,
          font: 2,
        );
        final held = Strings.mugsHeld(owned, wanted);
        final state = Strings.keptPastState(_day, owned, wanted: wanted);
        expect(state, contains(held));
        expect(state, contains(Strings.dateAndTime(_day)));
        await _show(tester, find.text(state));
        _whole(tester, find.text(state), 320);
        // No day that is long gone.
        final until = Strings.date(_day.add(CollectionFile.undoKept));
        expect(find.textContaining(until), findsNothing);
        // The way back is a target of its own above the button.
        final row = tester.getRect(
          find
              .descendant(
                of: find.widgetWithText(NoteRow, state),
                matching: find.byType(PencilPressable),
              )
              .first,
        );
        final button = tester.getRect(_delete);
        expect(row.height, greaterThanOrEqualTo(48));
        expect(button.height, greaterThanOrEqualTo(48));
        expect(button.top - row.bottom, greaterThanOrEqualTo(8));
        _whole(tester, find.text(Strings.deleteKept), 320);

        await _ask(tester);
        final body = Strings.deleteKeptBody(_day, owned, wanted: wanted);
        expect(body, contains(held));
        expect(body, contains(Strings.dateAndTime(_day)));
        _whole(tester, find.text(Strings.deleteKeptTitle), 320);
        _whole(tester, find.text(body), 320);
        for (final b in [_yes, _keep]) {
          await tester.ensureVisible(b);
          await tester.pumpAndSettle();
          expect(tester.getSize(b).height, greaterThanOrEqualTo(48));
          expect(b.hitTestable(), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
        await tester.tap(_keep);
        await tester.pumpAndSettle();
        expect(page.service.deleted, isEmpty);
      });
    }

    testWidgets('delete: asks, deletes that one and says so: $language', (
      tester,
    ) async {
      final mine = _aside(byUndo: true);
      final other = _aside(owned: 7, deletable: false);
      // Tall, so every row stays built.
      final page = await _open(
        tester,
        [mine, other],
        language: language,
        height: 4000,
      );
      expect(page.measured, 1);
      await _ask(tester);
      expect(find.text(Strings.deleteKeptBody(_day, 52)), findsOneWidget);
      // The safe answer is the coloured one.
      expect(tester.widget<PencilButton>(_keep).primary, isTrue);
      expect(tester.widget<PencilButton>(_yes).primary, isFalse);
      expect(page.service.deleted, isEmpty);
      await tester.tap(_yes);
      await tester.pumpAndSettle();
      expect(page.service.deleted, [mine]);
      expect(find.text(Strings.deleteKeptDone), findsOneWidget);
      expect(find.text(Strings.switchBackTitle), findsNothing);
      expect(find.text(Strings.undoRestoreTitle), findsOneWidget);
      expect(page.store.value.entries, hasLength(49));
      expect(find.text(Strings.sizeTitle), findsOneWidget);
      expect(page.measured, 2);
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });
  }

  testWidgets('before the day there is no delete button', (tester) async {
    await _open(tester, [_aside(deletable: false)]);
    final state = Strings.undoRestoreState(
      _day,
      52,
      _day.add(CollectionFile.undoKept),
    );
    await _show(tester, find.text(state));
    expect(find.text(Strings.deleteKept), findsNothing);
  });

  testWidgets('Keep, Back and a tap outside delete nothing', (tester) async {
    final page = await _open(tester, [_aside()]);
    for (final no in [
      () => tester.tap(_keep),
      () => tester.tapAt(const Offset(2, 2)),
      () => tester.binding.handlePopRoute(),
    ]) {
      await _ask(tester);
      expect(find.text(Strings.deleteKeptTitle), findsOneWidget);
      expectAnswers(
        tester,
        red: Strings.importKeep,
        white: Strings.deleteKept,
        no: Strings.importKeep,
      );
      await no();
      await tester.pumpAndSettle();
      expect(find.text(Strings.deleteKeptTitle), findsNothing);
      expect(find.byType(SafeScreen), findsOneWidget);
    }
    expect(page.service.deleted, isEmpty);
  });

  testWidgets('a double tap asks once, deletes once and stays on the page', (
    tester,
  ) async {
    final page = await _open(tester, [_aside(), _aside(owned: 7)]);
    await _show(tester, _delete.first);
    final row = tester.getCenter(_delete.first);
    await tester.tapAt(row);
    await tester.tapAt(row);
    await tester.pumpAndSettle();
    expect(find.byType(PencilNoteDialog), findsOneWidget);
    final yes = tester.getCenter(_yes);
    await tester.tapAt(yes);
    await tester.tapAt(yes);
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tapAt(yes);
    await tester.pumpAndSettle();
    expect(page.service.deleted, hasLength(1));
    expect(find.byType(PencilNoteDialog), findsNothing);
    expect(find.byType(SafeScreen), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 10));
  });

  for (final (name, set, message)
      in <(String, void Function(_Page, bool), String Function())>[
        (
          'a copy is saved',
          (p, on) => p.copy.busy = on,
          () => Strings.copyBusy,
        ),
        (
          'mugs are swapped',
          (p, on) {
            // A swap locks the store as well.
            p.service.busy = on;
            p.store.locked = on;
          },
          () => Strings.mugsBusy,
        ),
        (
          'nothing can be saved',
          (p, on) => p.store.locked = on,
          () => Strings.collectionReadOnly,
        ),
      ]) {
    testWidgets('while $name it says so, before and after the question', (
      tester,
    ) async {
      final page = await _open(tester, [_aside()]);
      await _show(tester, _delete);
      set(page, true);
      await tester.tap(_delete);
      await tester.pumpAndSettle();
      expect(find.text(Strings.deleteKeptTitle), findsNothing);
      expect(find.text(message()), findsWidgets);
      await tester.pumpAndSettle(const Duration(seconds: 12));

      set(page, false);
      await _ask(tester);
      set(page, true);
      await tester.tap(_yes);
      await tester.pumpAndSettle();
      expect(find.text(message()), findsWidgets);
      expect(page.service.deleted, isEmpty);
      await tester.pumpAndSettle(const Duration(seconds: 12));
    });
  }

  testWidgets('a row that goes leaves the page whole for a screen '
      'reader', (tester) async {
    // At this size the semantics broke when the row went before the note.
    final page = await _open(tester, [
      _aside(),
      _aside(owned: 7, deletable: false),
    ]);
    await _ask(tester);
    await tester.tap(_yes);
    await tester.pumpAndSettle();
    expect(page.service.deleted, hasLength(1));
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle(const Duration(seconds: 10));
  });

  testWidgets('a delete that fails says so and the row stays', (tester) async {
    final page = await _open(tester, [_aside()]);
    page.service.fails = true;
    await _ask(tester);
    await tester.tap(_yes);
    await tester.pumpAndSettle();
    expect(find.text(Strings.deleteKeptFailed), findsOneWidget);
    expect(_delete, findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 12));
  });

  testWidgets('a screen reader hears which mugs the button deletes', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _open(tester, [_aside()]);
    await _show(tester, _delete);
    expect(
      tester.getSemantics(_delete),
      isSemantics(
        isButton: true,
        hasTapAction: true,
        label: '${Strings.deleteKept}, ${Strings.keptPastState(_day, 52)}',
      ),
    );
    handle.dispose();
  });

  // Pictures for a person: DELETE_SHOTS=/some/folder flutter test <this file>
  final out = Platform.environment['DELETE_SHOTS'];
  for (final language in ['nb', 'fi']) {
    testWidgets('pictures: $language', skip: out == null, (tester) async {
      final page = await _open(tester, [
        _aside(owned: 52, wanted: 3),
      ], language: language);
      Future<void> shoot(String name) => tester.runAsync(() async {
        final boundary =
            page.shot.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$out/$name-$language.png')
            .writeAsBytesSync(bytes!.buffer.asUint8List());
      });
      await _show(tester, _delete);
      // The whole row, from its title on.
      await Scrollable.ensureVisible(
        tester.element(find.text(Strings.undoRestoreTitle)),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 400)),
      );
      await tester.pumpAndSettle();
      await shoot('row');
      await _ask(tester);
      await shoot('question');
    });
  }
}
