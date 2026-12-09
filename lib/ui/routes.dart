// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'motion/mug_flight.dart';
import 'motion/page_turn.dart';
import 'screens/about_screen.dart';
import 'screens/home_screen.dart';
import 'screens/mug_detail_screen.dart';
import 'screens/scenery_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/thanks_screen.dart';

/// The one route table of the app. Every screen is reached by a name from
/// here, and every route is built by [pageRoute], so a transition can be
/// swapped in one place.
abstract final class AppRoutes {
  static const String shelf = '/shelf';
  static const String missing = '/missing';

  /// A deep link to Home on its Overview tab.
  static const String overview = '/overview';
  static const String settings = '/settings';
  static const String scenery = '/settings/scenery';
  static const String thanks = '/settings/thanks';
  static const String about = '/settings/about';

  /// The screen the app opens with and goes back to: the tab of the "Opens
  /// with" setting.
  static const String home = '/';

  /// Not yet owned with the Wishlist filter chip already on.
  static const String missingWishlist = '/missing?wishlist=1';

  /// The shelf filtered to the owned mugs of [series].
  static String shelfSeries(String series) =>
      Uri(path: shelf, queryParameters: {'series': series}).toString();

  /// The route name of the detail screen of the mug with [id].
  static String mug(String id) => '/mug/${Uri.encodeComponent(id)}';

  /// Builds the route for [settings], or null if the name is unknown.
  static Route<void>? onGenerateRoute(RouteSettings settings) {
    final args = settings.arguments;
    final page = _page(settings.name, args is int ? args : null);
    return page == null ? null : pageRoute(settings, page);
  }

  /// A name that matches no route opens the home screen.
  static Route<void> onUnknownRoute(RouteSettings settings) =>
      pageRoute(settings, const HomeScreen(tab: HomeTab.shelf));

  /// The routes the app starts with: just one, never a stack built from the
  /// parts of a nested name.
  static List<Route<void>> onGenerateInitialRoutes(String name) => [
    onGenerateRoute(RouteSettings(name: name)) ??
        onUnknownRoute(const RouteSettings(name: home)),
  ];

  /// Wraps a screen in a route. The only place that picks a transition: the
  /// mug detail opens like a pop-up card (the mug flies off the shelf, owner
  /// decision 2026-12-09), every other screen turns the page (Q29).
  static Route<void> pageRoute(RouteSettings settings, Widget page) =>
      page is MugDetailScreen
      ? MugFlightRoute<void>(settings: settings, builder: (_) => page)
      : PageTurnRoute<void>(settings: settings, builder: (_) => page);

  /// Opens the detail screen of the mug with [id]. [placeholderSlot] is the
  /// colour slot the mug's cut-paper placeholder has in the list it was
  /// opened from (`MugPicture.placeholderSlots`), sent as the route's
  /// arguments so the mug that flies in keeps its colour. A deep link or an
  /// open with no slot shows the mug's own series slot.
  static Future<void> openMug(
    BuildContext context,
    String id, {
    int? placeholderSlot,
  }) => Navigator.of(context).pushNamed(mug(id), arguments: placeholderSlot);

  /// Swaps the current screen for [route]. Inside Home a tab switches in place
  /// instead (see `HomeTabs`).
  static Future<void> switchHome(BuildContext context, String route) =>
      Navigator.of(context).pushReplacementNamed(route);

  /// Goes back one screen, or to [home] if nothing is below this screen.
  static void back(BuildContext context) {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      navigator.pushReplacementNamed(home);
    }
  }

  static Widget? _page(String? name, [int? placeholderSlot]) {
    final uri = Uri.tryParse(name ?? '');
    final segments = uri?.pathSegments;
    if (uri == null || segments == null) return null;
    final series = uri.queryParameters['series'];
    return switch (segments) {
      [] => const OpeningHome(),
      ['shelf'] => HomeScreen(
        tab: HomeTab.shelf,
        series: series == null || series.isEmpty ? null : series,
      ),
      ['missing'] => HomeScreen(
        tab: HomeTab.missing,
        wishlistOnly: uri.queryParameters['wishlist'] == '1',
      ),
      ['overview'] => const HomeScreen(tab: HomeTab.overview),
      ['mug', final id] => MugDetailScreen(
        mugId: id,
        placeholderSlot: placeholderSlot,
      ),
      ['settings'] => const SettingsScreen(),
      ['settings', 'scenery'] => const SceneryScreen(),
      ['settings', 'thanks'] => const ThanksScreen(),
      ['settings', 'about'] => const AboutScreen(),
      _ => null,
    };
  }
}
