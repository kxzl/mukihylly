// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/capture_diagnostics.dart';
import '../../theme/app_theme.dart';

/// The camera diagnostics readout: a small dark box of `name: value` lines
/// and the latest events, for a screenshot when a phone test fails. Draws
/// nothing when [diagnostics] is null (a normal build). Ignores touches.
/// DEBUG ONLY developer text: English on purpose, not in `strings.dart`.
class DiagnosticsPanel extends StatelessWidget {
  const DiagnosticsPanel({super.key, required this.diagnostics});

  final CaptureDiagnostics? diagnostics;

  @override
  Widget build(BuildContext context) {
    final source = diagnostics;
    if (source == null) return const SizedBox.shrink();
    final colors = context.appColors;
    final style = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: colors.cream);
    return IgnorePointer(
      child: ListenableBuilder(
        listenable: source,
        builder: (context, _) {
          final lines = [
            for (final e in source.values.entries) '${e.key}: ${e.value}',
            ...source.events,
          ];
          if (lines.isEmpty) return const SizedBox.shrink();
          final readout = lines.join('\n');
          return DecoratedBox(
            key: const ValueKey('diagnostics-panel'),
            decoration: BoxDecoration(color: colors.inkFixed),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xs),
              child: Text(readout, style: style),
            ),
          );
        },
      ),
    );
  }
}
