import 'package:mukihylly/models/catalog.dart';

/// Invented names with long words, in the four languages of the app.
const _names = [
  ('Morning Ferry', 'Morgenferge', 'Aamulautta', 'Morgonfärja'),
  ('Rope and Anchor', 'Tau og anker', 'Köysi ja ankkuri', 'Rep och ankare'),
  ('Gull on a Post', 'Måke på en påle', 'Lokki tolpalla', 'Mås på en påle'),
  (
    'Lighthouse Keeper',
    'Fyrvokterens lykt',
    'Merimajakanvartijan lyhty',
    'Fyrvaktarens lykta',
  ),
  (
    'Fish Market Saturday',
    'Lørdagsfiskemarked',
    'Lauantaikalamarkkinat',
    'Lördagsfiskmarknad',
  ),
  ('Lamp in the Fog', 'Lampe i tåka', 'Lamppu sumussa', 'Lampa i dimman'),
  ('Old Boathouse', 'Det gamle naustet', 'Vanha venevaja', 'Gamla båthuset'),
  ('Low Tide', 'Fjære sjø', 'Laskuvesi', 'Lågvatten'),
  ('Net Menders', 'Garnbøterne', 'Verkkojenpaikkaajat', 'Nätlagarna'),
  ('Life Buoy', 'Livbøye', 'Pelastusrengas', 'Livboj'),
  ('Midsummer Sun', 'Midtsommersol', 'Juhannusaurinko', 'Midsommarsol'),
  ('Last Boat Home', 'Siste båt hjem', 'Viimeinen vene kotiin', 'Sista båten'),
];

/// The English name of the series of [seriesCatalog].
const String harbour = 'Harbour Mornings';

/// A catalog with one series of [count] mugs, `h0` to `h<count-1>`, one a year
/// from 1990 and named in turn, listed newest first, and one other mug.
Catalog seriesCatalog(int count) => Catalog.fromJson({
  'version': 1,
  'mugs': [
    for (var i = count - 1; i >= 0; i--)
      {
        'id': 'h$i',
        'name': _names[i % 12].$1,
        'name_nb': _names[i % 12].$2,
        'name_fi': _names[i % 12].$3,
        'name_sv': _names[i % 12].$4,
        'year': 1990 + i,
        'series': harbour,
        'series_nb': 'Havnemorgen',
        'series_fi': 'Sataman aamut',
        'series_sv': 'Hamnmorgnar',
      },
    {'id': 'other', 'name': 'Other Mug', 'year': 2000, 'series': 'Brook'},
  ],
});
