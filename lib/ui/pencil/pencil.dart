/// The hybrid pencil kit (style guide, "Hybrid pencil kit"): cut-paper
/// pieces with a scissor edge and a flat sliver, a tapered two-pass pencil
/// line, edge hatching, off-register plates and one faint grain tile. Every
/// piece is a cached picture keyed by kind, shape, size bucket, seed and
/// theme; widgets read only the theme.
library;

export 'pencil_cache.dart' show PencilPictureCache, PencilPainter;
export 'pencil_geometry.dart' show pencilHash, pencilTilt;
export 'pencil_grain.dart' show PencilGrain;
export 'pencil_painters.dart' show PencilMugShape, PencilMugPattern;
export 'pencil_press.dart';
export 'pencil_widgets.dart';
