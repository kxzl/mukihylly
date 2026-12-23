// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../models/mug.dart';
import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../collection_scope.dart';
import '../../icons/pencil_icons.dart';
import '../../pencil/pencil.dart';
import '../../ui_scale.dart';
import '../../widgets/missing_mug.dart';
import '../../widgets/whole_name.dart';

/// What was chosen on the card of a missing mug.
enum MissingMugChoice { have, want, unwant, more }

/// The card of a mug the user does not have, on the page of its series: what
/// it is, and "I have it" as the big button. Null when it was only closed.
Future<MissingMugChoice?> showMissingMugCard(BuildContext context, Mug mug) {
  final store = CollectionScope.storeOf(context);
  return showPencilDialog<MissingMugChoice>(
    context,
    builder: (_) => _MissingMugCard(
      mug: mug,
      wished: store.value.isWishlisted(mug.id),
      known: !store.readOnly || store.moveFailed,
    ),
  );
}

class _MissingMugCard extends StatelessWidget {
  const _MissingMugCard({
    required this.mug,
    required this.wished,
    required this.known,
  });

  final Mug mug;
  final bool wished;

  /// False when the saved mugs could not be read (see `SeriesMugLook.known`).
  final bool known;

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    final ink = style.colors.noteInk;
    final roomy = UiScale.isRoomy(context);
    final line = pencilLabelStyle(context, AppTextSizes.bodyLarge, ink);
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.xs,
      children: [
        Semantics(
          header: true,
          child: WholeName(
            mug.localName,
            joints: mug.nameJoints,
            style: style.sectionTitle.copyWith(color: ink),
          ),
        ),
        if (mug.year case final year?) Text(year.toString(), style: line),
        if (mug.retired case final gone?)
          Text(Strings.retiredIn(gone), style: line),
        if (known) Text(Strings.youDoNotHaveIt, style: line),
        if (wished) Text(Strings.onYourWishlist, style: line),
      ],
    );
    final picture = MissingMug(
      mug: mug,
      // Beside the words it leaves them room for a whole line.
      size: HomeBookTokens.shelfMugMax * (roomy ? 1 : 0.8),
    );
    Widget button(
      String key,
      String label,
      MissingMugChoice? choice, {
      PencilGlyph? glyph,
      int index = 1,
    }) => PencilButton(
      key: ValueKey(key),
      label: label,
      glyph: glyph,
      glyphSize: AppIconSizes.small,
      stackGlyph: false,
      primary: choice == MissingMugChoice.have,
      index: index,
      maxLines: 3,
      tight: true,
      onPressed: () => Navigator.of(context).pop(choice),
    );
    return PencilNoteDialog(
      title: mug.localName,
      // With large text the words have the width under the picture.
      heading: roomy
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(child: picture),
                words,
              ],
            )
          : Row(
              spacing: AppSpacing.sm,
              children: [
                picture,
                Expanded(child: words),
              ],
            ),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.s,
        children: [
          button(
            'card-have',
            Strings.iHaveIt,
            MissingMugChoice.have,
            glyph: PencilGlyph.plus,
            index: 0,
          ),
          wished
              ? button(
                  'card-unwant',
                  Strings.wishTake,
                  MissingMugChoice.unwant,
                  glyph: PencilGlyph.wishlistFilled,
                )
              : button(
                  'card-want',
                  Strings.iWantIt,
                  MissingMugChoice.want,
                  glyph: PencilGlyph.wishlistOutline,
                ),
          button(
            'card-more',
            Strings.moreAboutMug,
            MissingMugChoice.more,
            index: 2,
          ),
          button('card-close', Strings.captureClose, null, index: 3),
        ],
      ),
    );
  }
}
