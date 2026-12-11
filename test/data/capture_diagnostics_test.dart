import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/capture_diagnostics.dart';

void main() {
  test('a name keeps its latest value and its first place', () {
    final d = CaptureDiagnostics();
    d.set('camera', 'id 0');
    d.set('preview', '1280x720');
    d.set('camera', 'id 1');

    expect(d.values.keys, ['camera', 'preview']);
    expect(d.values['camera'], 'id 1');
  });

  test('events carry the time and only the latest ones are kept', () {
    final d = CaptureDiagnostics(now: () => DateTime(2026, 12, 11, 9, 5, 7));
    for (var i = 0; i < CaptureDiagnostics.maxEvents + 2; i++) {
      d.event('e$i');
    }

    expect(d.events.length, CaptureDiagnostics.maxEvents);
    expect(d.events.first, '09:05:07 e2');
    expect(d.events.last, '09:05:07 e7');
  });

  test('listeners hear every change', () {
    final d = CaptureDiagnostics();
    var heard = 0;
    d.addListener(() => heard++);

    d.set('a', 'b');
    d.event('c');

    expect(heard, 2);
  });

  test('time stores the milliseconds, also when the action throws', () {
    fakeAsync((async) {
      final d = CaptureDiagnostics();
      d.time('ok', () async => 1);
      d.time<void>('bad', () async => throw StateError('x')).ignore();
      async.flushMicrotasks();

      expect(d.values['ok'], endsWith(' ms'));
      expect(d.values['bad'], endsWith(' ms'));
    });
  });

  test('the readout is on in a test (debug) run', () {
    expect(kCaptureDiagnostics, isTrue);
  });
}
