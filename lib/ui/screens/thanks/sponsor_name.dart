// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../pencil/pencil.dart';

/// A sponsor's name on the sponsors page. A tap on it sends up three lamp
/// stars from the name, once, in [PencilTokens.starBurst] (they grow, rise and
/// fade; transform and opacity only). Reduced motion: the stars appear and
/// fade in 150 ms without moving. Nothing is saved or unlocked; the stars take
/// no touches and say nothing to a screen reader.
class SponsorName extends StatefulWidget {
  const SponsorName({super.key, required this.name, required this.style});

  final String name;
  final TextStyle style;

  @override
  State<SponsorName> createState() => _SponsorNameState();
}

class _SponsorNameState extends State<SponsorName>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _tap() {
    final motion = AppMotion.of(context);
    _c.duration = motion.reduced ? motion.fade : PencilTokens.starBurst;
    _c.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final reduced = AppMotion.of(context).reduced;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: _tap,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.centerLeft,
        children: [
          Text(widget.name, style: widget.style),
          Positioned(
            left: 0,
            top: -PencilTokens.starsSize.height * 0.7,
            child: ExcludeSemantics(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _c,
                  builder: (context, _) {
                    final t = _c.value;
                    if (!_c.isAnimating) return const SizedBox.shrink();
                    final star = SizedBox.fromSize(
                      size: PencilTokens.starsSize,
                      child: const PencilDoodle.stars(),
                    );
                    if (reduced) return Opacity(opacity: 1 - t, child: star);
                    final grow =
                        PencilTokens.starBurstFrom +
                        (PencilTokens.starBurstTo -
                                PencilTokens.starBurstFrom) *
                            Curves.easeOutBack.transform(t);
                    return Opacity(
                      opacity: t < 0.45
                          ? 1
                          : 1 - Curves.easeIn.transform((t - 0.45) / 0.55),
                      child: Transform.translate(
                        offset: Offset(0, -12 * Curves.easeOut.transform(t)),
                        child: Transform.scale(scale: grow, child: star),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
