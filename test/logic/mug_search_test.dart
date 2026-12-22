import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/logic/mug_search.dart';
import 'package:mukihylly/models/catalog.dart';
import 'package:mukihylly/models/mug.dart';

final Catalog catalog = Catalog.fromJson({
  'version': 1,
  'mugs': [
    {'id': 'f', 'name': 'Winter Forest', 'year': 2012, 'series': 'Winter mugs'},
    {
      'id': 'b',
      'name': 'Bonfire',
      'series': 'Winter mugs',
      'aliases': ['Muki nuotio'],
    },
    {'id': 'g', 'name': 'Green', 'name_sv': 'Grön', 'series': 'First colours'},
    {'id': 's', 'name': 'Spring Winter', 'year': 2017},
  ],
});

String ids(Iterable<Mug> mugs) => mugs.map((m) => m.id).join(',');

String search(String query) => ids(searchMugs(catalog, catalog.mugs, query));

void main() {
  test('an empty query gives every mug', () => expect(search(' '), 'f,b,g,s'));

  test('names that start with the query come first, series last', () {
    expect(search('winter'), 'f,s,b');
  });

  test('other names, series, year, accents and case all match', () {
    expect(search('NUOTIO'), 'b');
    expect(search('grön'), 'g');
    expect(search('gron'), 'g');
    expect(search('2012'), 'f');
    expect(search('forest winter'), 'f');
    expect(search('colours'), 'g');
  });

  test('a typing mistake finds the close name, nonsense nothing', () {
    expect(search('wintr forrest'), '');
    expect(ids(closestMugs(catalog, 'wintr forrest')), 'f');
    expect(ids(closestMugs(catalog, 'bonfrie')), 'b');
    expect(ids(closestMugs(catalog, 'qqqqqq')), '');
    expect(ids(closestMugs(catalog, 'zz')), '');
  });

  test('a year with no mugs lists no other years as close', () {
    expect(search('2018'), '');
    expect(ids(closestMugs(catalog, '2018')), '');
    expect(ids(closestMugs(catalog, 'winter 2018')), '');
  });

  test('other names survive a round trip', () {
    final bonfire = catalog.mugs[1];
    expect(Mug.fromJson(bonfire.toJson()), bonfire);
    expect(Mug.fromJson(bonfire.toJson()).aliases, ['Muki nuotio']);
  });
}
