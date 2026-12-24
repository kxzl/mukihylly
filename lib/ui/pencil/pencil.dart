/// The hybrid pencil kit (style guide, "Hybrid pencil kit"): cut-paper
/// pieces with a scissor edge and a flat sliver, a tapered two-pass pencil
/// line, edge hatching, off-register plates and one faint grain tile. Every
/// piece is a cached picture keyed by kind, shape, size bucket, seed and
/// theme; widgets read only the theme.
library;

export 'pencil_cache.dart'
    show
        PencilPictureCache,
        PencilImageCache,
        PencilImageTier,
        PencilPainter,
        pencilReassemble;
export 'foot_shadow.dart';
export 'pencil_critters.dart';
export 'pencil_geometry.dart'
    show PencilPopUp, PencilShadowInk, pencilHash, pencilHashText, pencilTilt;
export 'pencil_grain.dart' show PencilGrain;
// The card look around content a screen draws itself (a photo, a flight).
export 'pencil_note.dart';
export 'pencil_painters.dart'
    show
        PencilMugShape,
        PencilMugPattern,
        PencilDoodleKind,
        PencilPiecePainter,
        TagLook,
        CardPainter;
export 'pencil_press.dart';
export 'pencil_print.dart';
export 'pencil_star_burst.dart';
export 'pencil_widgets.dart';
