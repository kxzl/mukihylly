import 'package:flutter/foundation.dart';

import 'dart:math' as math;

import '../pencil/pencil_critters.dart';

/// One key frame of a pet's small move: from [at] on, the critter is drawn as
/// [kind] in [pose] (see `CritterPainter.pose`).
@immutable
class PetFrame {
  const PetFrame(this.at, this.kind, this.pose);

  final int at;
  final PencilCritterKind kind;
  final int pose;
}

/// The small move a pet makes once, after a page turn or a tap: a few key
/// frames swapped in time, and for a critter with no frames of its own a
/// short hop. Never loops; the last frame is the plain picture again.
@immutable
class PetMove {
  const PetMove(this.frames, this.length, {this.hop = 0});

  /// Key frames in order of [PetFrame.at], in milliseconds.
  final List<PetFrame> frames;

  /// The move in milliseconds.
  final int length;

  /// How far the critter rises on a hop, in dp, or 0 for none.
  final double hop;

  /// The move of [kind].
  static PetMove of(PencilCritterKind kind) => switch (kind) {
    PencilCritterKind.catSleeping => const PetMove([
      PetFrame(0, PencilCritterKind.catSleeping, 1),
      PetFrame(150, PencilCritterKind.catSleeping, 2),
      PetFrame(300, PencilCritterKind.catSleeping, 3),
      PetFrame(450, PencilCritterKind.catSleeping, 1),
      PetFrame(600, PencilCritterKind.catSleeping, 0),
    ], 700),
    PencilCritterKind.bird || PencilCritterKind.birdHop => const PetMove([
      PetFrame(0, PencilCritterKind.bird, 1),
      PetFrame(150, PencilCritterKind.bird, 2),
      PetFrame(300, PencilCritterKind.bird, 3),
      PetFrame(450, PencilCritterKind.bird, 2),
      PetFrame(600, PencilCritterKind.birdHop, 0),
      PetFrame(800, PencilCritterKind.bird, 0),
    ], 900),
    PencilCritterKind.dogSleeping => const PetMove([
      PetFrame(0, PencilCritterKind.dogSleeping, 1),
      PetFrame(150, PencilCritterKind.dogSleeping, 0),
      PetFrame(250, PencilCritterKind.dogSleeping, 2),
      PetFrame(400, PencilCritterKind.dogSleeping, 3),
      PetFrame(550, PencilCritterKind.dogSleeping, 2),
      PetFrame(700, PencilCritterKind.dogSleeping, 0),
    ], 800),
    PencilCritterKind.dogSitting => const PetMove([
      PetFrame(0, PencilCritterKind.dogSitting, 1),
      PetFrame(150, PencilCritterKind.dogSitting, 2),
      PetFrame(300, PencilCritterKind.dogSitting, 3),
      PetFrame(450, PencilCritterKind.dogSitting, 1),
      PetFrame(600, PencilCritterKind.dogSitting, 0),
    ], 700),
    PencilCritterKind.catSitting => const PetMove(
      [PetFrame(0, PencilCritterKind.catSitting, 0)],
      350,
      hop: 6,
    ),
  };

  /// The frame at [ms] into the move: the last one that has started.
  PetFrame frameAt(int ms) {
    var frame = frames.first;
    for (final f in frames) {
      if (f.at <= ms) frame = f;
    }
    return frame;
  }

  /// How high the critter stands above its place at [ms], in dp: one smooth
  /// hop over the whole move, or 0.
  double riseAt(int ms) {
    if (hop == 0 || ms <= 0 || ms >= length) return 0;
    return hop * math.sin(math.pi * ms / length);
  }
}
