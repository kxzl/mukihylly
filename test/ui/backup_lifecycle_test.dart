import 'dart:io';
import 'dart:ui';

import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/backup_service.dart';
import 'package:mukihylly/data/backup_status.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/folder_copy.dart';
import 'package:mukihylly/ui/backup_lifecycle.dart';

class _Store extends CollectionStore {
  _Store(Directory dir) : super(file: CollectionFile(() async => dir));

  int flushes = 0;

  @override
  Future<void> flush() async => flushes++;
}

class _Status extends BackupStatus {
  int saves = 0;

  @override
  Future<void> save() async => saves++;
}

class _Copy extends AutoCopyService {
  _Copy({required super.backup, required super.status});

  int copies = 0;

  @override
  Future<void> copyIfDue() async => copies++;
}

void main() {
  testWidgets('saves the collection as soon as the app is not in front, and '
      'writes the backup state and copy once it is paused', (tester) async {
    final dir = Directory.systemTemp.createTempSync('lifecycle');
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = _Store(dir);
    addTearDown(store.dispose);
    final status = _Status();
    final copy = _Copy(
      backup: BackupService(
        store: store,
        documents: () async => dir,
        temp: () async => dir,
      ),
      status: status,
    );
    await tester.pumpWidget(
      BackupLifecycle(
        store: store,
        status: status,
        autoCopy: copy,
        child: const SizedBox(),
      ),
    );
    expect(copy.copies, 1, reason: 'the one that was due at the start');

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect((store.flushes, status.saves, copy.copies), (1, 0, 1));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    expect((store.flushes, status.saves, copy.copies), (3, 1, 2));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect((store.flushes, status.saves, copy.copies), (3, 1, 2));
  });
}
