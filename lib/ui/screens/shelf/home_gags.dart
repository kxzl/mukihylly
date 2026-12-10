import '../../book/book.dart';

/// The places on Home where a critter may land ([BookGag], owner decision
/// D8): the right end of the first shelf step (bird), the left foot of the
/// shelf (cat) and the first rim on Not yet owned (bird).
abstract final class HomeGags {
  static const shelfBird = BookGagSpot('shelf-bird');
  static const shelfCat = BookGagSpot('shelf-cat');
  static const missingRim = BookGagSpot('missing-rim');
}
