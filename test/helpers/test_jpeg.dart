/// Small JPEGs made in code: the markers are real, the picture data is not.
/// The builders of the relay's tests (`tools/relay/test/jpeg.ts`), so the two
/// checks are held against the same files.
library;

import 'dart:typed_data';

List<int> ascii(String s) => s.codeUnits;

List<int> segment(int marker, [List<int> data = const []]) => [
  0xff,
  marker,
  (data.length + 2) >> 8,
  (data.length + 2) & 255,
  ...data,
];

List<int> sof(int width, int height, [int marker = 0xc0, int precision = 8]) =>
    segment(marker, [
      precision,
      height >> 8,
      height & 255,
      width >> 8,
      width & 255,
      3, 1, 34, 0, 2, 17, 1, 3, 17, 1, //
    ]);

final List<int> app0 = segment(0xe0, [
  ...ascii('JFIF\x00'),
  1, 1, 0, 0, 1, 0, 1, 0, 0, //
]);
final List<int> icc = segment(0xe2, [...ascii('ICC_PROFILE\x00'), 1, 1, 0, 0]);
final List<int> dqt = segment(0xdb, List.filled(65, 1));
final List<int> dht = segment(0xc4, List.filled(20, 0));
final List<int> sos = segment(0xda, [3, 1, 0, 2, 17, 3, 17, 0, 63, 0]);

/// [extra] is put after APP0. The file is padded with zeros to [size] bytes
/// and ends with the end marker.
Uint8List jpeg({
  int width = 2000,
  int height = 1500,
  int frame = 0xc0,
  List<int> extra = const [],
  int size = 100000,
}) {
  final head = [
    0xff, 0xd8, ...app0, ...extra, ...dqt, //
    ...sof(width, height, frame), ...dht, ...sos,
  ];
  final out = Uint8List(size > head.length + 2 ? size : head.length + 2);
  out.setAll(0, head);
  out.setAll(out.length - 2, [0xff, 0xd9]);
  return out;
}
