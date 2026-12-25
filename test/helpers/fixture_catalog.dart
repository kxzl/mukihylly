import 'package:mukihylly/models/catalog.dart';

/// A small catalog with every kind of mug the list screens treat differently.
/// The names are invented.
Catalog fixtureCatalog({int extra = 0}) => Catalog.fromJson({
  'version': 1,
  'mugs': [
    {
      'id': 'alpha',
      'name': 'Alpha Mug',
      'name_nb': 'Alfakopp',
      'year': 2001,
      'series': 'Brook',
      'series_nb': 'Bekk',
      'shop': 'in_stock',
    },
    {
      'id': 'beta',
      'name': 'Beta Mug',
      'year': 2010,
      'series': 'Acorn',
      'retired': 2015,
      'edition': 'seasonal',
    },
    {
      'id': 'gamma',
      'name': 'Gamma Mug',
      'edition': 'limited',
      'shop': 'in_stock',
      'value_hint': {'low': 20, 'high': 40, 'currency': 'EUR'},
    },
    {'id': 'delta', 'name': 'Delta Mug', 'year': 2005, 'retired': 2008},
    for (var i = 0; i < extra; i++)
      {'id': 'extra-$i', 'name': 'Extra ${i.toString().padLeft(4, '0')}'},
  ],
});
