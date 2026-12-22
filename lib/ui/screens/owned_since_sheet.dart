import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../models/owned_since.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../pencil/pencil.dart';
import '../ui_scale.dart';

/// Asks when the user got a mug: an exact day, only the year, or "I do not
/// know". Returns the choice, or null when the user cancels. [added] is the day
/// the mug was added in the app (the start of the calendar when the user never
/// edited it), [today] the latest day that can be picked.
Future<OwnedSince?> showOwnedSinceSheet(
  BuildContext context, {
  required OwnedSince current,
  required DateTime added,
  required DateTime today,
}) => showPencilDialog<OwnedSince>(
  context,
  builder: (context) =>
      OwnedSinceSheet(current: current, added: added, today: today),
);

/// The three choices in a note: "Exact date" with a button for the calendar,
/// "Only the year" with a list of years, and "I do not know". Save and Cancel
/// at the bottom. Nothing is stored until Save.
class OwnedSinceSheet extends StatefulWidget {
  const OwnedSinceSheet({
    super.key,
    required this.current,
    required this.added,
    required this.today,
  });

  final OwnedSince current;
  final DateTime added;
  final DateTime today;

  @override
  State<OwnedSinceSheet> createState() => _OwnedSinceSheetState();
}

class _OwnedSinceSheetState extends State<OwnedSinceSheet> {
  /// Height of one row of a choice or of the year list.
  static const double _row = AppSizes.tap;

  /// How many years show at once in the list.
  static const int _yearsShown = 4;

  /// The most the calendar's text grows on screen.
  static const double _calendarText = 1.3;

  late OwnedSinceKind _kind;
  late DateTime _date;
  late int _year;
  late final ScrollController _years;

  @override
  void initState() {
    super.initState();
    final c = widget.current;
    // An app date starts as an exact day: the date the screen showed.
    _kind = c.kind == OwnedSinceKind.app ? OwnedSinceKind.exact : c.kind;
    _date = _clampDay(c.date ?? widget.added);
    _year = c.year ?? _date.year;
    _years = ScrollController(
      initialScrollOffset: (widget.today.year - _clampYear(_year)) * _row,
    );
  }

  @override
  void dispose() {
    _years.dispose();
    super.dispose();
  }

  DateTime get _first => DateTime(OwnedSince.firstYear);

  DateTime _clampDay(DateTime day) => day.isAfter(widget.today)
      ? widget.today
      : (day.isBefore(_first) ? _first : day);

  int _clampYear(int year) =>
      year.clamp(OwnedSince.firstYear, widget.today.year);

  OwnedSince get _result => switch (_kind) {
    OwnedSinceKind.exact => OwnedSince.exact(_date),
    OwnedSinceKind.year => OwnedSince.inYear(_clampYear(_year)),
    _ => const OwnedSince.unknown(),
  };

  /// The calendar is drawn at its own size, not zoomed by the size step, and
  /// its text grows less: its cells cannot grow, so more cuts the days and
  /// the month.
  Widget _calendar(BuildContext context, Widget child) {
    final zoom = UiScale.factorOf(context);
    final media = MediaQuery.of(context);
    final size = media.size * zoom;
    return FittedBox(
      child: SizedBox.fromSize(
        size: size,
        child: MediaQuery(
          data: media.copyWith(
            size: size,
            padding: media.padding * zoom,
            viewPadding: media.viewPadding * zoom,
            viewInsets: media.viewInsets * zoom,
            textScaler: TextScaler.linear(
              math.min(_calendarText, UiScale.textFactorOf(context)),
            ),
          ),
          child: child,
        ),
      ),
    );
  }

  Future<void> _pickDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: _first,
      lastDate: widget.today,
      builder: (context, child) => _calendar(context, child!),
    );
    if (picked != null && mounted) {
      setState(() {
        _kind = OwnedSinceKind.exact;
        _date = picked;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final years = widget.today.year - OwnedSince.firstYear + 1;
    return PencilNoteDialog(
      title: Strings.ownedSheetTitle,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Choice(
            key: const ValueKey('owned-exact'),
            label: Strings.ownedExact,
            selected: _kind == OwnedSinceKind.exact,
            onTap: () => setState(() => _kind = OwnedSinceKind.exact),
          ),
          if (_kind == OwnedSinceKind.exact)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.s),
              child: PencilButton(
                key: const ValueKey('owned-pick-day'),
                label: '${Strings.ownedPickDay}: ${Strings.date(_date)}',
                primary: false,
                index: 1,
                maxLines: 3,
                onPressed: _pickDay,
              ),
            ),
          _Choice(
            key: const ValueKey('owned-year'),
            label: Strings.ownedYearOnly,
            selected: _kind == OwnedSinceKind.year,
            onTap: () => setState(() => _kind = OwnedSinceKind.year),
          ),
          if (_kind == OwnedSinceKind.year)
            Semantics(
              label: Strings.ownedYearList,
              child: Padding(
                // Under the label, so the years read as part of "Only the year".
                padding: const EdgeInsetsDirectional.only(
                  start: PencilTokens.radioSize + AppSpacing.sm,
                ),
                child: SizedBox(
                  height: _row * _yearsShown,
                  child: ListView.builder(
                    key: const ValueKey('owned-year-list'),
                    controller: _years,
                    itemExtent: _row,
                    itemCount: years,
                    itemBuilder: (context, i) {
                      final year = widget.today.year - i;
                      return _Choice(
                        key: ValueKey('owned-year-$year'),
                        label: '$year',
                        selected: _year == year,
                        onTap: () => setState(() => _year = year),
                      );
                    },
                  ),
                ),
              ),
            ),
          _Choice(
            key: const ValueKey('owned-unknown'),
            label: Strings.ownedUnknown,
            selected: _kind == OwnedSinceKind.unknown,
            onTap: () => setState(() => _kind = OwnedSinceKind.unknown),
          ),
        ],
      ),
      actions: [
        PencilButton(
          key: const ValueKey('owned-cancel'),
          label: Strings.dialogCancel,
          pullTab: true,
          primary: false,
          index: 1,
          onPressed: () => Navigator.of(context).pop(),
        ),
        PencilButton(
          key: const ValueKey('owned-save'),
          label: Strings.ownedSave,
          pullTab: true,
          onPressed: () => Navigator.of(context).pop(_result),
        ),
      ],
    );
  }
}

/// One tappable row: a radio mark and a label, at least a finger tall.
class _Choice extends StatelessWidget {
  const _Choice({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    inMutuallyExclusiveGroup: true,
    selected: selected,
    child: PencilPressable(
      onTap: onTap,
      semanticLabel: label,
      builder: (context, press, lift, focused) => PencilLiftChild(
        press: press,
        lift: lift,
        child: ConstrainedBox(
          // Half a dp over 48: the note tilts a little, and the tilt shaves
          // the measured height of the row to 47.99.
          constraints: const BoxConstraints(minHeight: AppSizes.tap + 0.5),
          child: Row(
            spacing: AppSpacing.sm,
            children: [
              PencilRadioMark(selected: selected),
              Expanded(
                child: Text(
                  label,
                  style: selected
                      ? const TextStyle(fontWeight: AppFontWeights.title)
                      : null,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
