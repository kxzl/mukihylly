import '../../book/book.dart';

/// The places on Home where a critter may land ([BookGag], owner decision
/// D8): the shelf's own short step under the last one (the cat, the dog or
/// the bird)
/// and the first heart disc on Not yet owned (bird).
abstract final class HomeGags {
  static const shelfBird = BookGagSpot('shelf-bird');
  static const shelfCat = BookGagSpot('shelf-cat', sleepy: true);
  static const shelfDog = BookGagSpot('shelf-dog');
  static const missingHeart = BookGagSpot('missing-heart');
}
