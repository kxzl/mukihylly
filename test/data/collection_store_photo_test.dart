import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/collection_entry.dart';

import '../helpers/fake_catalog.dart';

void main() {
  test('a photo is set on an owned mug and shows in the saved JSON', () {
    final store = fakeCollection();
    store.mark('alpha', Mark.owned);

    store.setPhoto('alpha', 'photos/alpha.png', at: 5);

    final entry = store.value.entryOf('alpha')!;
    expect(entry.photo, 'photos/alpha.png');
    expect(entry.photoAt, 5);
    expect(entry.toJson()['photo'], 'photos/alpha.png');
  });

  test('the cut-out flag belongs to the photo it was set with', () {
    final store = fakeCollection();
    store.mark('alpha', Mark.owned);

    store.setPhoto('alpha', 'photos/alpha.png', at: 5, cutout: true);
    expect(store.value.entryOf('alpha')!.photoCutout, isTrue);
    expect(store.value.entryOf('alpha')!.toJson()['photoCutout'], isTrue);

    store.setPhoto('alpha', 'photos/alpha.png', at: 6);
    expect(store.value.entryOf('alpha')!.photoCutout, isFalse);
    expect(
      store.value.entryOf('alpha')!.toJson().containsKey('photoCutout'),
      isFalse,
    );
  });

  test('a mug that is not owned takes no photo', () {
    final store = fakeCollection();

    store.setPhoto('alpha', 'photos/alpha.png', at: 5);
    expect(store.value.entryOf('alpha'), isNull);

    store.mark('alpha', Mark.wishlist);
    store.setPhoto('alpha', 'photos/alpha.png', at: 5);
    expect(store.value.entryOf('alpha')!.photo, isNull);
  });

  test('a path outside the photos folder is refused', () {
    final store = fakeCollection();
    store.mark('alpha', Mark.owned);

    store.setPhoto('alpha', '../alpha.png', at: 5);

    expect(store.value.entryOf('alpha')!.photo, isNull);
  });

  test('moving to the wishlist and back keeps the photo', () {
    final store = fakeCollection();
    store.mark('alpha', Mark.owned);
    store.setPhoto('alpha', 'photos/alpha.png', at: 5);

    store.mark('alpha', Mark.wishlist);
    expect(store.value.entryOf('alpha')!.photo, 'photos/alpha.png');
    store.mark('alpha', Mark.owned);

    expect(store.value.entryOf('alpha')!.photo, 'photos/alpha.png');
  });

  test('clearing forgets the photo, and a mug without one is left alone', () {
    final store = fakeCollection();
    store.mark('alpha', Mark.owned);
    var notified = 0;
    store.addListener(() => notified++);

    store.clearPhoto('alpha');
    expect(notified, 0);

    store.setPhoto('alpha', 'photos/alpha.png', at: 5);
    store.clearPhoto('alpha');
    expect(store.value.entryOf('alpha')!.photo, isNull);
    expect(store.value.entryOf('alpha')!.photoAt, isNull);
  });

  test('the Undo of a removal brings the photo reference back', () {
    final store = fakeCollection();
    store.mark('alpha', Mark.owned);
    store.setPhoto('alpha', 'photos/alpha.png', at: 5);
    final before = store.value.entryOf('alpha')!;

    store.unmark('alpha');
    store.restore('alpha', before);

    expect(store.value.entryOf('alpha')!.photo, 'photos/alpha.png');
  });
}
