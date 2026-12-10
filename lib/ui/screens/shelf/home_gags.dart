import '../../book/book.dart';

/// The places on Home where a critter may land ([BookGag], owner decision
/// D8): the right end of the first shelf step (bird), the cat's own step
/// under the shelf and the first heart disc on Not yet owned (bird).
abstract final class HomeGags {
  static const shelfBird = BookGagSpot('shelf-bird');
  static const shelfCat = BookGagSpot('shelf-cat');
  static const missingHeart = BookGagSpot('missing-heart');
}
