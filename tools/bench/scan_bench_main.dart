// A throwaway entry point that times the steps of one live-scan frame on a
// phone or emulator, in a profile build (AOT, no debug checks):
//
//   flutter build apk --profile -t tools/bench/scan_bench_main.dart
//
// It reads the pictures in `<documents>/fake-frames` (`tools/push_frames.sh`) and the model and vectors in
// `<documents>/recognition` (`tools/recognition/push.sh`), and prints one line per picture and a summary
// with the tag `scan-bench` (`adb logcat -s flutter | grep scan-bench`). Not part of the app.
import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/widgets.dart';
import 'package:mukihylly/data/fake_frames_gateway.dart';
import 'package:mukihylly/data/fake_subject_segmenter.dart';
import 'package:mukihylly/data/frame_analyzer.dart';
import 'package:mukihylly/data/photo_pipeline.dart';
import 'package:mukihylly/data/tflite_mug_matcher.dart';
import 'package:mukihylly/logic/camera_frame.dart';
import 'package:mukihylly/logic/frame_gate.dart';
import 'package:mukihylly/logic/match_render.dart';
import 'package:mukihylly/logic/png_encoder.dart';
import 'package:path_provider/path_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  void say(String s) => debugPrint('scan-bench: $s');
  final docs = await getApplicationDocumentsDirectory();
  final matcher = await TfliteMugMatcher.ifInstalled(docs);
  if (matcher == null) {
    say('no matcher installed');
    return;
  }
  final files =
      Directory('${docs.path}/fake-frames')
          .listSync()
          .whereType<File>()
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  const segmenter = FakeSubjectSegmenter();
  final stages = <String, List<int>>{};
  void add(String k, int ms) => (stages[k] ??= []).add(ms);
  for (var round = 0; round < 3; round++) {
    for (final f in files) {
      final w = Stopwatch()..start();
      final cut = await segmenter.cut(f);
      final cutMs = w.elapsedMilliseconds;
      final image = cut.image;
      w
        ..reset()
        ..start();
      final baked = await Isolate.run(
        () => bakeOrNormalize(image, 'scan-live'),
      );
      final bakeMs = w.elapsedMilliseconds;
      w
        ..reset()
        ..start();
      final fast = await Isolate.run(() => encodePng(renderMatchInput(image)));
      final fastMs = w.elapsedMilliseconds;
      w
        ..reset()
        ..start();
      final r1 = await matcher.match(baked.png);
      final matchMs = w.elapsedMilliseconds;
      w
        ..reset()
        ..start();
      final r2 = await matcher.match(fast);
      final fastMatchMs = w.elapsedMilliseconds;
      final frame = CameraFrame.rgba(image, atMs: 0);
      w
        ..reset()
        ..start();
      final cs = await Isolate.run(() {
        final c = frame.crop(const FrameRegion(0, 0, 1, 1), maxSide: 640);
        return cropStats(c);
      });
      final cropMs = w.elapsedMilliseconds;
      // Round 0 warms the model and the code; the numbers are rounds 1 and 2.
      if (round > 0) {
        add('cut (fake segmenter)', cutMs);
        add('bake', bakeMs);
        add('fast render', fastMs);
        add('match of the bake', matchMs);
        add('match of the fast picture', fastMatchMs);
        add('crop + stats (one-off isolate)', cropMs);
      }
      say(
        '${f.uri.pathSegments.last} round $round: cut $cutMs, bake $bakeMs, '
        'fast $fastMs, match(bake) $matchMs ${r1.top.first.mugId} '
        '${r1.top.first.score.toStringAsFixed(3)}, match(fast) $fastMatchMs '
        '${r2.top.first.mugId} ${r2.top.first.score.toStringAsFixed(3)}, '
        'crop $cropMs, sharp ${cs.sharpness.toStringAsFixed(2)}',
      );
    }
  }
  // The loop path as the screen runs it: the whole analyzer on a camera frame
  // of each photo (what the fake frame source streams), with the fast render
  // (the default) and with the bake.
  final scratch = Directory('${docs.path}/bench-one');
  for (final fast in [true, false]) {
    final analyzer = LiveFrameAnalyzer(
      segmenter: segmenter,
      matcher: matcher,
      fastRender: fast,
    );
    final key = fast ? 'loop, fast render' : 'loop, bake';
    for (var round = 0; round < 3; round++) {
      for (final f in files) {
        if (scratch.existsSync()) scratch.deleteSync(recursive: true);
        scratch.createSync(recursive: true);
        f.copySync('${scratch.path}/one.png');
        final gateway = FakeFramesGateway(
          scratch,
          showFor: const Duration(seconds: 30),
          every: const Duration(milliseconds: 20),
        );
        await gateway.open();
        final got = Completer<CameraFrame>();
        await gateway.startFrames((fr) {
          if (!got.isCompleted) got.complete(fr);
        });
        final frame = await got.future;
        await gateway.stopFrames();
        await gateway.dispose();
        final total = Stopwatch()..start();
        final o = await analyzer.analyze(frame, const FrameRegion(0, 0, 1, 1));
        final ms = total.elapsedMilliseconds;
        if (o is FrameMatched) {
          say(
            '$key ${f.uri.pathSegments.last} round $round: total $ms, '
            '${o.timings} -> ${o.result.top.first.mugId} '
            '${o.result.top.first.score.toStringAsFixed(3)}',
          );
          if (round > 0) {
            add('$key: total', ms);
            add('$key: render', o.timings.renderMs);
            add('$key: match', o.timings.matchMs);
          }
        } else {
          say('$key ${f.uri.pathSegments.last}: $o');
        }
      }
    }
    await analyzer.dispose();
  }
  for (final e in stages.entries) {
    final v = [...e.value]..sort();
    say(
      'SUMMARY ${e.key}: median ${v[v.length ~/ 2]} ms, '
      'min ${v.first}, max ${v.last}, n ${v.length}',
    );
  }
  say('DONE');
}
