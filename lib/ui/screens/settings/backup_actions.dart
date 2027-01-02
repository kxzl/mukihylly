import 'dart:async';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../data/backup_platform.dart';
import '../../../data/backup_service.dart';
import '../../../data/backup_status.dart';
import '../../../data/collection_file.dart';
import '../../../data/collection_store.dart';
import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../book/book_tabs.dart';
import '../../backup_scope.dart';
import '../../collection_scope.dart';
import '../../motion/motion_specs.dart';
import '../../motion/sticky_note_toast.dart';
import '../../pencil/pencil.dart';
import '../../widgets/toggle_mark.dart';

/// What a backup problem says on a sticky note.
String backupProblemText(BackupProblem problem) => switch (problem) {
  BackupProblem.notAPack => Strings.importNotAPack,
  BackupProblem.damaged => Strings.importDamaged,
  BackupProblem.noCollection => Strings.importNoCollection,
  BackupProblem.badCollection => Strings.importBadCollection,
  BackupProblem.newerVersion => Strings.importNewer,
  BackupProblem.unreadable => Strings.importUnreadable,
  BackupProblem.notReplaced => Strings.importFailed,
  BackupProblem.phoneFull => Strings.phoneFull,
};

/// What a failed automatic copy says.
String copyProblemText(CopyProblem problem) => switch (problem) {
  CopyProblem.lost => Strings.copyProblemLost,
  CopyProblem.failed => Strings.copyProblemFailed,
};

/// True, with a note that says so, when the mugs cannot be swapped now: this
/// session saves nothing, or a copy is being fetched or saved.
bool _cannotSwap(BuildContext context) {
  if (refuseIfReadOnly(context, CollectionScope.storeOf(context))) return true;
  final busy = BackupScope.of(context).busy;
  if (busy && fetchingCopy.value) {
    _waitForFetch(context);
    return true;
  }
  if (busy || BackupScope.autoCopyOf(context).running) {
    StickyNoteToast.show(context, message: Strings.copyBusy);
    return true;
  }
  return false;
}

/// Asks, then puts [aside] back: the row on the safe page and the card on My
/// mugs about mugs that could not be read.
Future<void> askBringBack(
  BuildContext context,
  SetAsideCollection aside,
) async {
  final mugs = aside.state.ownedCount;
  final wanted = aside.state.wishlistIds.length;
  final undo = aside.until != null;
  final switchBack = undo && aside.byUndo;
  final ok = await showPencilConfirm(
    context,
    title: switchBack
        ? Strings.switchBackTitle
        : undo
        ? Strings.undoRestoreTitle
        : Strings.restoreAsideTitle,
    message: undo
        ? Strings.undoRestoreBody(
            aside.at,
            mugs,
            DateTime.now().add(CollectionFile.undoKept),
            wanted: wanted,
          )
        : Strings.restoreAsideBody(mugs, wanted: wanted),
    confirmLabel: switchBack
        ? Strings.switchBackYes
        : undo
        ? Strings.undo
        : Strings.importReplace,
    cancelLabel: Strings.importCancel,
    // It takes the place of the mugs of now, if there are any.
    loses: BackupScope.of(context).store.value.entries.isNotEmpty,
  );
  if (!ok || !context.mounted) return;
  await bringBack(
    context,
    aside,
    done: undo ? Strings.undoRestoreDone : Strings.restoreAsideDone,
  );
}

/// Puts [aside] back and says so with [done], or says what went wrong. True
/// when it is back. A note lies over the page meanwhile: nothing can be marked,
/// undone or started, and the page cannot be left, before the mugs are in place.
Future<bool> bringBack(
  BuildContext context,
  SetAsideCollection aside, {
  required String done,
}) async {
  if (_cannotSwap(context)) return false;
  final service = BackupScope.of(context);
  final status = BackupScope.statusOf(context);
  final store = service.store;
  // What the user tapped can be gone once there are mugs (the card on an empty
  // My mugs): how it ended is then told on the page that is open.
  final page = _Page(context);
  final work = service
      .restoreSetAside(aside)
      .then<Object?>((_) => null, onError: (Object e) => e);
  final failure = await showPencilDialog<Object>(
    context,
    barrierDismissible: false,
    builder: (_) => _WorkingNote(work),
  );
  // The mugs kept aside are back; an Undo of a copy is not that.
  if (failure == null && aside.until == null) status.setUnreadNotice(false);
  final note = await page.note();
  if (note == null || !note.mounted) return failure == null;
  if (failure == null) {
    _replacedAll(note);
    StickyNoteToast.show(note, message: done);
    return true;
  }
  if (!_tellBrokenOff(note, store)) {
    _error(
      note,
      isPhoneFull(failure) ? Strings.phoneFull : Strings.restoreAsideFailed,
      about: SlipTopic.restore,
    );
  }
  return false;
}

/// Other mugs have taken the place of all: what said that could not be done no
/// longer holds, and an Undo from before is for the mugs that went.
void _replacedAll(BuildContext context) {
  StickyNoteToast.settle(context, SlipTopic.restore);
  StickyNoteToast.dismissAction(context);
}

/// True, with a note, when a swap broke off half way: the next start finishes
/// it. Nothing is saved until then, so an Undo from before can do nothing.
bool _tellBrokenOff(BuildContext context, CollectionStore store) {
  if (!store.staysReadOnly) return false;
  StickyNoteToast.dismissAction(context);
  return refuseIfReadOnly(context, store);
}

/// "Getting your mugs..." over the page until [work] is done. Back and a tap
/// outside do not close it. It gives what went wrong, or null.
class _WorkingNote extends StatefulWidget {
  const _WorkingNote(this.work);

  final Future<Object?> work;

  @override
  State<_WorkingNote> createState() => _WorkingNoteState();
}

class _WorkingNoteState extends State<_WorkingNote> {
  @override
  void initState() {
    super.initState();
    widget.work.then((failure) {
      if (!mounted) return;
      // Its own route only: a question may have opened over the note.
      final route = ModalRoute.of(context)!;
      if (route.isCurrent) {
        Navigator.of(context).pop(failure);
      } else if (route.isActive) {
        Navigator.of(context).removeRoute<Object?>(route, failure);
      }
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    child: PencilNoteDialog(title: Strings.importWorking),
  );
}

/// With [again] the note has a "Try again" button, but not while an Undo is on
/// offer: with a button it would take that slip's place, and the Undo comes
/// first. What failed can be started again from Settings.
void _error(
  BuildContext context,
  String message, {
  required SlipTopic? about,
  VoidCallback? again,
}) {
  if (!context.mounted) return;
  final retry = StickyNoteToast.isKeeping(context) ? null : again;
  StickyNoteToast.show(
    context,
    message: message,
    tint: StickyTint.heart,
    isError: true,
    about: about,
    actionLabel: retry == null ? null : Strings.scanRetry,
    onAction: retry,
  );
}

/// Says that no folder could be picked for the automatic copy.
void tellPickFailed(BuildContext context) =>
    _error(
      context,
      copyProblemText(CopyProblem.lost),
      about: SlipTopic.autoCopy,
    );

/// Says how a try at the automatic copy ended: [written], or why not.
void tellCopy(BuildContext context, {required bool written}) {
  final problem = written ? null : BackupScope.statusOf(context).problem;
  var message = Strings.copySaved;
  if (problem != null) {
    message = copyProblemText(problem);
  } else if (!written) {
    // Nothing was copied: say why in one line, never "saved".
    final store = CollectionScope.storeOf(context);
    message = store.value.entries.isEmpty && !store.readOnly
        ? Strings.copyNothingYet
        : Strings.copyNotNow;
  }
  if (written) StickyNoteToast.settle(context, SlipTopic.autoCopy);
  StickyNoteToast.show(
    context,
    message: message,
    tint: problem == null ? StickyTint.lamp : StickyTint.heart,
    isError: problem != null,
    about: SlipTopic.autoCopy,
  );
}

/// Goes on with what the user chose on a system screen when Android had closed
/// the app behind it ([LatePick]): they come back to a newly started app. A
/// copy is brought back only after the usual question.
Future<void> finishLatePick(BuildContext context) async {
  final copy = BackupScope.autoCopyOf(context);
  final store = BackupScope.of(context).store;
  // A late save may still be writing: what is marked from here on is not in it.
  final before = store.dataRevision;
  final pick = await BackupScope.of(context).takeLate();
  if (pick == null) return;
  // The start may have begun an automatic copy: nothing is swapped meanwhile.
  await copy.idle();
  if (!context.mounted) return;
  switch (pick) {
    case LateOpen(:final open):
      // The choice is taken only once: it waits for a job that runs now.
      final service = BackupScope.of(context);
      while (service.busy) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        if (!context.mounted) return;
      }
      await importBackup(context, late: open);
    case LateSave(done: true):
      BackupScope.statusOf(
        context,
      ).noteFileMade(since: store.dataRevision - before);
      StickyNoteToast.settle(context, SlipTopic.copy);
      // Longer than usual: they come back to another page than they left.
      StickyNoteToast.show(
        context,
        message: Strings.copySaved,
        hold: MotionSpecs.noteHoldUndo,
      );
    case LateSave(:final damaged):
      _error(
        context,
        damaged ? Strings.saveDamaged : Strings.exportFailed,
        // No other copy that works makes a damaged one good.
        about: damaged ? null : SlipTopic.copy,
        again: () => exportBackup(context, onPhone: true),
      );
    case LateFolder(:final folder?):
      final written = await copy.use(folder);
      if (context.mounted) tellCopy(context, written: written);
    case LateFolder():
      tellPickFailed(context);
  }
}

/// "Save a copy now" (and "Send my mugs"): writes the copy and opens the share
/// sheet, or with [onPhone] the "save as" screen. A second tap while the file is
/// being made says to wait. After the
/// sheet closes it says only what is known. With no mug there is nothing to
/// send or to remember.
Future<void> exportBackup(BuildContext context, {bool onPhone = false}) async {
  final service = BackupScope.of(context);
  if (service.busy) {
    if (fetchingCopy.value) {
      _waitForFetch(context);
    } else {
      StickyNoteToast.show(context, message: Strings.copyBusy);
    }
    return;
  }
  final store = service.store;
  // A session that cannot read the mugs cannot copy them: say that, not that
  // a file could not be read.
  if (refuseIfReadOnly(context, store)) return;
  if (store.value.entries.isEmpty) {
    StickyNoteToast.show(context, message: Strings.copyNothingYet);
    return;
  }
  // The app can be used while the file is written: how it ended is told also
  // when this page was left.
  final page = _Page(context);
  String message;
  var isError = true;
  var made = false;
  service.busy = true;
  try {
    final sent = onPhone
        ? await service.exportAndSave()
        : await service.exportAndShare();
    isError = false;
    made = sent;
    message = !sent
        ? Strings.copyNotSent
        : onPhone
        ? Strings.copySaved
        : Strings.copyMade;
  } on BackupException catch (e) {
    message = backupProblemText(e.problem);
  } on PlatformException catch (e) {
    message = e.code == 'damaged' ? Strings.saveDamaged : Strings.exportFailed;
  } catch (_) {
    message = Strings.exportFailed;
  } finally {
    service.busy = false;
  }
  final note = await page.note();
  if (note == null || !note.mounted) return;
  if (isError) {
    _error(
      note,
      message,
      about: message == Strings.saveDamaged ? null : SlipTopic.copy,
    );
  } else {
    if (made) StickyNoteToast.settle(note, SlipTopic.copy);
    StickyNoteToast.show(note, message: message);
  }
}

/// The note about a copy being fetched, so it can be taken away.
StickyNoteToastHandle? _fetchNote;

/// Says [message] until the file is here or given up.
void _tellFetch(BuildContext context, String message) {
  _fetchNote = StickyNoteToast.show(
    context,
    message: message,
    hold: const Duration(hours: 1),
  );
}

/// A tap while a copy is still being fetched.
void _waitForFetch(BuildContext context) =>
    _tellFetch(context, Strings.fetchingCopyWait);

/// A context inside the page that is open now, for a note that outlives the
/// page it came from. Inside the tabs' inset where the page has one, so the
/// note stands above the tabs. Null while that page is not built yet.
BuildContext? _openPage(NavigatorState navigator) {
  late Route<void> top;
  // Looks at the top route and pops nothing.
  navigator.popUntil((route) {
    top = route as Route<void>;
    return true;
  });
  final page = (top as ModalRoute<void>).subtreeContext;
  if (page == null) return null;
  var found = page;
  void visit(Element element) {
    final inset = element.widget is BookTabsInset;
    element.visitChildElements((child) {
      if (inset) found = child;
      visit(child);
    });
  }

  found.visitChildElements(visit);
  return found;
}

/// The page a job was started on, which may be left while the job runs.
class _Page {
  _Page(this.context)
    : navigator = Navigator.of(context),
      route = ModalRoute.of(context);

  final BuildContext context;
  final NavigatorState navigator;
  final ModalRoute<Object?>? route;

  // A popped page is still mounted while it slides away.
  bool get left => !context.mounted || !(route?.isActive ?? true);

  /// Where a note about the job goes: this page, or the one that is open once
  /// it was left, waiting until that one is built. Null when the app is gone.
  Future<BuildContext?> note() async {
    while (left) {
      if (!navigator.mounted) return null;
      final open = _openPage(navigator);
      if (open != null) return open;
      await WidgetsBinding.instance.endOfFrame;
    }
    return context;
  }
}

/// "Bring a copy back" (and "Get my mugs back"): picks a file, checks it, asks before it replaces
/// anything, then restores it. Any problem leaves the collection as it was
/// and shows a message. With [late] the file was picked before this start of
/// the app: a problem then offers "Try again", for the button is on another page.
/// If the page is left before the question, nothing is brought back, and a note
/// on the open page says so, with "Try again".
Future<void> importBackup(
  BuildContext context, {
  Future<File> Function()? late,
}) async {
  final service = BackupScope.of(context);
  final status = BackupScope.statusOf(context);
  // Said first: this phone may not be able to bring a copy back now.
  if (_cannotSwap(context)) return;
  final store = service.store;
  final again = late == null ? null : () => importBackup(context);
  final page = _Page(context);
  bool left() => page.left;
  Future<void> tellLeft() async {
    final open = await page.note();
    if (open == null || !open.mounted) return;
    _error(
      open,
      Strings.importLeft,
      about: SlipTopic.restore,
      again: () {
        final now = _openPage(page.navigator);
        if (now != null) importBackup(now);
      },
    );
  }

  Future<void> failed(String message) async =>
      left()
      ? tellLeft()
      : _error(context, message, about: SlipTopic.restore, again: again);
  BackupPreview? preview;
  SetAsideCollection? replaced;
  service.busy = true;
  File? file;
  // A file from a cloud folder can be slow: say so while it is fetched.
  void note() {
    if (!fetchingCopy.value) {
      _fetchNote?.dismiss();
    } else if (context.mounted) {
      _tellFetch(context, Strings.fetchingCopy);
    }
  }

  fetchingCopy.addListener(note);
  try {
    file = await (late ?? service.pickFile)();
    if (file == null) return;
    if (left()) {
      unawaited(tellLeft());
      return;
    }
    final checked = preview = await service.inspect(file);
    if (!context.mounted || left()) {
      unawaited(tellLeft());
      return;
    }
    final result = await showPencilDialog<_ImportResult>(
      context,
      builder: (_) => _ImportDialog(service: service, preview: checked),
    );
    if (result == null || !context.mounted) return;
    final problem = result.problem;
    if (_tellBrokenOff(context, store)) return;
    if (problem != null || result.failed) {
      _error(
        context,
        problem == null ? Strings.importFailed : backupProblemText(problem),
        about: SlipTopic.restore,
      );
    } else {
      replaced = result.replaced;
    }
  } on BackupException catch (e) {
    failed(backupProblemText(e.problem));
  } on PlatformException catch (e) {
    failed(switch (e.code) {
      'stalled' => Strings.fetchStalled,
      'full' => Strings.phoneFull,
      _ => Strings.importUnreadable,
    });
  } catch (_) {
    failed(Strings.importUnreadable);
  } finally {
    service.busy = false;
    fetchingCopy.removeListener(note);
    // Restored or not, the picker's copy of the file is done with.
    if (file != null) unawaited(service.discardPicked(file));
  }
  if (preview == null || replaced == null) return;
  // Cleared before the note: the app may be killed while it is open.
  final unread = status.unreadNotice;
  status.setUnreadNotice(false);
  if (!context.mounted) return;
  _replacedAll(context);
  if (replaced.state.entries.isEmpty) {
    // There was no mug to go back to.
    StickyNoteToast.show(
      context,
      message: Strings.importDone(
        preview.owned,
        preview.photos,
        wanted: preview.wanted,
      ),
    );
  } else if (await _askUndo(context, preview, replaced) && context.mounted) {
    if (await bringBack(context, replaced, done: Strings.undoRestoreDone)) {
      if (unread) status.setUnreadNotice(true);
    }
  }
}

/// Says what was brought back, with Undo. It has no clock: it waits until the
/// user chooses, however slowly they read or listen. Back and a tap outside
/// keep the mugs; the Undo then waits on the safe page. While a copy is being
/// saved Undo cannot run: the note says so and stays. True for Undo.
Future<bool> _askUndo(
  BuildContext context,
  BackupPreview preview,
  SetAsideCollection replaced,
) async {
  final autoCopy = BackupScope.autoCopyOf(context);
  var wait = false;
  final undo = await showPencilDialog<bool>(
    context,
    builder: (_) => StatefulBuilder(
      builder: (context, setState) => PencilNoteDialog(
        title: Strings.importDoneTitle,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              Strings.importDone(
                preview.owned,
                preview.photos,
                wanted: preview.wanted,
              ),
            ),
            const SizedBox(height: AppSpacing.s),
            Text(Strings.importUndoKept(replaced.until!)),
            if (wait) ...[
              const SizedBox(height: AppSpacing.s),
              Semantics(liveRegion: true, child: Text(Strings.copyBusy)),
            ],
          ],
        ),
        actions: pencilAnswers(
          no: Strings.importKeep,
          onNo: () => Navigator.of(context).pop(false),
          yes: Strings.undo,
          onYes: () => autoCopy.running
              ? setState(() => wait = true)
              : Navigator.of(context).pop(true),
          loses: true,
        ),
      ),
    ),
  );
  return undo ?? false;
}

/// How the confirm dialog ended. A null result means the user cancelled.
class _ImportResult {
  const _ImportResult({this.replaced, this.problem, this.failed = false});

  /// What the copy replaced.
  final SetAsideCollection? replaced;

  final BackupProblem? problem;
  final bool failed;
}

/// Says what will happen on a sticky note and waits for a yes. Nothing is replaced before the
/// user taps Replace. While it restores, both buttons are off.
class _ImportDialog extends StatefulWidget {
  const _ImportDialog({required this.service, required this.preview});

  final BackupService service;
  final BackupPreview preview;

  @override
  State<_ImportDialog> createState() => _ImportDialogState();
}

class _ImportDialogState extends State<_ImportDialog> {
  bool _working = false;

  Future<void> _replace() async {
    setState(() => _working = true);
    _ImportResult result;
    try {
      result = _ImportResult(
        replaced: await widget.service.apply(widget.preview),
      );
    } on BackupException catch (e) {
      result = _ImportResult(problem: e.problem);
    } catch (_) {
      result = const _ImportResult(failed: true);
    }
    if (mounted) Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final preview = widget.preview;
    final now = widget.service.store.value;
    // With no mug here nothing is replaced, and there will be no Undo.
    final empty = now.entries.isEmpty;
    return PopScope(
      // Back and a tap outside do not close the note while it restores: the
      // restore pops it.
      canPop: !_working,
      child: PencilNoteDialog(
        title: empty ? Strings.importTitle : Strings.importConfirmTitle,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              empty ? Strings.importConfirmEmpty : Strings.importConfirmBody,
            ),
            const SizedBox(height: AppSpacing.s),
            Text(Strings.importYouHave(now.ownedCount, now.wishlistIds.length)),
            Text(
              Strings.importFileHas(
                preview.owned,
                preview.wanted,
                preview.photos,
              ),
            ),
            if (_working) Text(Strings.importWorking),
          ],
        ),
        actions: pencilAnswers(
          no: Strings.importCancel,
          onNo: _working ? null : () => Navigator.of(context).pop(),
          yes: empty ? Strings.switchBackYes : Strings.importReplace,
          onYes: _working ? null : _replace,
          loses: !empty,
        ),
      ),
    );
  }
}
