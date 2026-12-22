// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../book/book.dart';

/// A page of the book for everything but Home and its three tabs: a thin
/// wrapper on a [BookPage] (low crease, endpaper print) with the dog-ear
/// [DogEarBack] and the title on the sign in its header.
///
/// Give it the floor as [slivers] (`SubPage.slivers`): the page applies the
/// side margins, scrolls them, and pads the end of the floor itself, so
/// they add no bottom padding. Lists inside use `SliverList.builder`.
///
/// Without a scene session above it (a widget test) the wall is a flat panel.
class SubPage extends StatelessWidget {
  /// The floor as slivers: the form every package E screen uses.
  const SubPage.slivers({
    super.key,
    required this.title,
    required this.slivers,
    this.crease = BookCrease.low,
    this.print = BookPrint.endpaper,
    this.wallProps = const [],
    this.gagSpots = const [],
    this.front = false,
  });

  final String title;

  /// The floor content.
  final List<Widget> slivers;

  final BookCrease crease;
  final BookPrint print;

  /// Stand-ups on the stage behind the floor ([BookPage.wallProps]).
  final List<Widget> wallProps;

  /// Where a critter may land ([BookPage.gagSpots]).
  final List<BookGagSpot> gagSpots;

  /// Draw the scene's front layer in front of the floor. Off by default on
  /// sub-pages: their text scrolls, and grass drawn over it cuts the line.
  final bool front;

  /// The room the floor leaves at its sides: the gutter and the page stack
  /// edge, plus a margin.
  static EdgeInsets margin() => EdgeInsets.fromLTRB(
    BookGutter.width + AppSpacing.m,
    AppSpacing.s,
    BookTokens.stackEdge + AppSpacing.m,
    0,
  );

  @override
  Widget build(BuildContext context) {
    return BookPage(
      pageKey: 'sub:$title',
      crease: crease,
      print: print,
      front: front,
      wallProps: wallProps,
      gagSpots: gagSpots,
      header: BookHeader(title: title, back: true),
      slivers: [
        SliverPadding(
          padding: margin(),
          sliver: SliverMainAxisGroup(slivers: slivers),
        ),
      ],
    );
  }
}
