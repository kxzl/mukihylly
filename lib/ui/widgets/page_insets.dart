import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../scene/scene_front.dart';
import 'home_nav_inset.dart';

export 'home_nav_inset.dart';

/// The bottom padding a list at the foot of a page gives itself: the larger
/// of the nav strip's room ([HomeNavInset]) and the scene front's
/// ([SceneFront.insetOf]), never their sum, as the strip stands on the front.
double pageBottomInset(BuildContext context) =>
    math.max(HomeNavInset.of(context), SceneFront.insetOf(context));
