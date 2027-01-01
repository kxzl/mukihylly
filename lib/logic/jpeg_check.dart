import 'dart:typed_data';

/// The marker check of a photo before it leaves the phone. It walks the
/// segments of the JPEG and decodes no pixel.
///
/// The relay checks the same (`tools/relay/src/jpeg.ts` and `fields.ts`), and
/// what passes here must pass there. The limits are the relay's. This check is
/// stricter in one way: the relay stops at the first scan, this one reads to
/// the end and wants nothing after the end marker.

const int photoMinBytes = 100000;
const int photoMaxBytes = 8000000;
const int photoMinShortSide = 1500;
const int photoMaxLongSide = 4096;

/// The first scan header must end within this many bytes.
const int photoHeadBytes = 64 * 1024;

/// What [checkCleanJpeg] found: [fault] is null for a file that may be sent.
/// Only then are [width] and [height] set.
typedef JpegCheck = ({String? fault, int width, int height});

JpegCheck _refused(String fault) => (fault: fault, width: 0, height: 0);

const int _soi = 0xd8;
const int _eoi = 0xd9;
const int _sos = 0xda;
const int _app0 = 0xe0;
const int _app2 = 0xe2;
const int _sof0 = 0xc0;
const int _sof2 = 0xc2;
// Quantisation tables, Huffman tables, restart interval.
const Set<int> _tables = {0xdb, 0xc4, 0xdd};
const List<int> _jfif = [0x4a, 0x46, 0x49, 0x46, 0]; // "JFIF\0"
const List<int> _icc = [
  0x49, 0x43, 0x43, 0x5f, 0x50, 0x52, 0x4f, 0x46, 0x49, 0x4c, 0x45, 0, //
]; // "ICC_PROFILE\0"

/// The size limits and the markers of a whole file.
JpegCheck checkCleanJpeg(Uint8List file) {
  if (file.length < photoMinBytes) return _refused('under the byte limit');
  if (file.length > photoMaxBytes) return _refused('over the byte limit');
  return checkJpegMarkers(file);
}

/// The markers alone. Allowed: a plain JFIF header, a colour profile, the
/// tables, one baseline or progressive frame of an allowed size, the scans and
/// the end marker as the last two bytes. Everything else is refused: EXIF and
/// XMP (APP1), a multi-picture index or gain map (APP2), APP13, comments, and
/// any segment nobody asked for.
///
/// This proves which segments there are, not that what they hold is harmless:
/// a colour profile, a table or the picture data could carry anything. The
/// promise that nothing hidden leaves rests on `CleanPhoto.kt`, which encodes
/// the file from a new bitmap.
JpegCheck checkJpegMarkers(Uint8List file) {
  final length = file.length;
  if (length < 2 || file[0] != 0xff || file[1] != _soi) {
    return _refused('not a JPEG');
  }
  var at = 2;
  var width = 0;
  var height = 0;
  var scanned = false;

  bool startsWith(int from, List<int> text) {
    for (var i = 0; i < text.length; i++) {
      if (from + i >= length || file[from + i] != text[i]) return false;
    }
    return true;
  }

  while (true) {
    // The picture data of a scan. In it 0xff is followed by 0 (a data byte) or
    // by a restart marker.
    if (scanned) {
      while (at < length && file[at] != 0xff) {
        at++;
      }
      if (at + 1 < length) {
        final next = file[at + 1];
        if (next == 0 || (next >= 0xd0 && next <= 0xd7)) {
          at += 2;
          continue;
        }
      }
    }
    if (at >= length || file[at] != 0xff) {
      return _refused('cut or not a marker');
    }
    while (at < length && file[at] == 0xff) {
      at++; // fill bytes
    }
    if (at >= length) return _refused('cut');
    final marker = file[at];
    if (marker == _eoi && scanned) {
      return at + 1 == length
          ? (fault: null, width: width, height: height)
          : _refused('data after the end');
    }
    if (at + 2 >= length) return _refused('cut');
    final size = (file[at + 1] << 8) | file[at + 2]; // counts its own two bytes
    final data = at + 3;
    final end = at + 1 + size;
    if (size < 2 || end > length) return _refused('wrong length');
    if (marker == _sos) {
      if (width == 0) return _refused('no frame before the scan');
      if (!scanned && end > photoHeadBytes) {
        return _refused('the first scan is too far in');
      }
      scanned = true;
    } else if (_tables.contains(marker)) {
      // Nothing to look at.
    } else if (scanned) {
      return _refused('segment ${_name(marker)} after a scan');
    } else if (marker == _sof0 || marker == _sof2) {
      if (width != 0 || size < 8 || file[data] != 8) {
        return _refused('frame');
      }
      height = (file[data + 1] << 8) | file[data + 2];
      width = (file[data + 3] << 8) | file[data + 4];
      final short = width < height ? width : height;
      final long = width < height ? height : width;
      if (short < photoMinShortSide || long > photoMaxLongSide) {
        return _refused('pixels');
      }
    } else if (marker == _app2) {
      if (size < 2 + _icc.length || !startsWith(data, _icc)) {
        return _refused('APP2 that is no colour profile');
      }
    } else if (marker == _app0) {
      // The plain JFIF header only: 16 is its size without a thumbnail.
      if (size != 16 || !startsWith(data, _jfif)) return _refused('APP0');
    } else {
      return _refused('segment ${_name(marker)}');
    }
    at = end;
  }
}

String _name(int marker) => '0x${marker.toRadixString(16)}';
