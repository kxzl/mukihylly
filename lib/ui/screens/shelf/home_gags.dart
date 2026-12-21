import '../../book/book.dart';

/// The places on Home where a critter may land ([BookGag], owner decision
/// D8): the shelf's own short step under the last one (the cat, the dog, the
/// hedgehog or the bird), the first heart disc on Not yet owned (bird) and the
/// edge of its scene (fox).
abstract final class HomeGags {
  static const shelfBird = BookGagSpot('shelf-bird');
  static const shelfCat = BookGagSpot('shelf-cat', sleepy: true);
  static const shelfDog = BookGagSpot('shelf-dog');
  static const shelfHedgehog = BookGagSpot('shelf-hedgehog');
  static const missingHeart = BookGagSpot('missing-heart');
  static const missingFox = BookGagSpot('missing-fox');
}
