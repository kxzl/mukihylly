// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../config.dart';
import 'motion/flipbook_flick.dart';
import 'motion/mug_flight.dart';
import 'motion/page_turn.dart';
import 'screens/about_screen.dart';
import 'screens/feedback_screen.dart';
import 'screens/find_screen.dart';
import 'screens/home_screen.dart';
import 'screens/mug_detail_screen.dart';
import 'screens/new_phone_screen.dart';
import 'screens/scanner_page.dart';
import 'screens/scenery_screen.dart';
import 'screens/series_screen.dart';
import 'screens/settings/pages.dart';
import 'screens/settings/room.dart';
import 'screens/settings_screen.dart';
import 'screens/sponsors_screen.dart';
import 'screens/whats_new_screen.dart';

/// The one route table of the app. Every screen is reached by a name from
/// here, and every route is built by [pageRoute], so a transition can be
/// swapped in one place.
abstract final class AppRoutes {
  static const String shelf = '/shelf';
  static const String missing = '/missing';

  /// A deep link to Home on its Overview tab.
  static const String overview = '/overview';

  /// The search over the whole catalog.
  static const String find = '/find';
  static const String settings = '/settings';
  static const String safe = '/settings/safe';
  static const String pictures = '/settings/pictures';
  static const String look = '/settings/look';

  /// Removing downloads, under Pictures and camera.
  static const String room = '/settings/room';
  static const String myMugs = '/settings/my-mugs';
  static const String scenery = '/settings/scenery';
  static const String about = '/settings/about';
  static const String sponsors = '/settings/sponsors';
  static const String whatsNew = '/settings/whats-new';
  static const String newPhone = '/settings/new-phone';

  /// The form that sends a report, only in a build with a relay.
  static const String feedback = '/feedback';

  /// What the camera still needs, when it cannot open yet.
  static const String scanner = '/scanner';

  /// The screen the app opens with and goes back to: the tab of the "Opens
  /// with" setting.
  static const String home = '/';

  /// Not yet owned with the Wishlist filter chip already on.
  static const String missingWishlist = '/missing?wishlist=1';

  /// The page of one whole series, by its English name.
  static String series(String name) => '/series/${Uri.encodeComponent(name)}';

  /// The route name of the detail screen of the mug with [id].
  static String mug(String id) => '/mug/${Uri.encodeComponent(id)}';

  /// Builds the route for [settings], or null if the name is unknown.
  static Route<void>? onGenerateRoute(RouteSettings settings) {
    final page = _page(settings.name);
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
  /// decision 2026-12-09), every other screen slides in like a sheet of
  /// paper as a book page ([BookTurnRoute], owner decision 2026-12-21).
  /// Every screen can play the flipbook flick ([FlipbookFlick]).
  static Route<void> pageRoute(RouteSettings settings, Widget page) =>
      page is MugDetailScreen
      ? MugFlightRoute<void>(
          settings: settings,
          builder: (_) => FlipbookFlick(child: page),
        )
      : BookTurnRoute<void>(
          settings: settings,
          builder: (_) => FlipbookFlick(child: page),
        );

  /// Opens the detail screen of the mug with [id]. The mug looks the same
  /// there as in the list: colour, pattern and shape come from the mug.
  static Future<void> openMug(BuildContext context, String id) =>
      Navigator.of(context).pushNamed(mug(id));

  /// Swaps the current screen for [route]. Inside Home a tab switches in place
  /// instead (see `HomeTabs`).
  static Future<void> switchHome(BuildContext context, String route) =>
      Navigator.of(context).pushReplacementNamed(route);

  /// Goes back one screen, or to [home] if nothing is below this screen. A
  /// screen's [PopScope] is asked first, as for the system Back.
  static void back(BuildContext context) {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.maybePop();
    } else {
      navigator.pushReplacementNamed(home);
    }
  }

  static Widget? _page(String? name) {
    final uri = Uri.tryParse(name ?? '');
    final segments = uri?.pathSegments;
    if (uri == null || segments == null) return null;
    return switch (segments) {
      [] => const OpeningHome(),
      ['shelf'] => const HomeScreen(tab: HomeTab.shelf),
      ['missing'] => HomeScreen(
        tab: HomeTab.missing,
        wishlistOnly: uri.queryParameters['wishlist'] == '1',
      ),
      ['overview'] => const HomeScreen(tab: HomeTab.overview),
      ['scanner'] => const ScannerPage(),
      ['feedback'] when AppConfig.relayUrl != null => const FeedbackScreen(),
      ['series', final name] => SeriesScreen(series: name),
      ['mug', final id] => MugDetailScreen(mugId: id),
      ['find'] => const FindScreen(),
      ['settings'] => const SettingsScreen(),
      ['settings', 'safe'] => const SafeScreen(),
      ['settings', 'pictures'] => const PicturesScreen(),
      ['settings', 'look'] => const LookScreen(),
      ['settings', 'room'] => const RoomScreen(),
      ['settings', 'my-mugs'] => const MyMugsScreen(),
      ['settings', 'scenery'] => const SceneryScreen(),
      ['settings', 'about'] => const AboutScreen(),
      ['settings', 'whats-new'] => const WhatsNewScreen(),
      ['settings', 'sponsors'] when AppConfig.sponsors =>
        const SponsorsScreen(),
      ['settings', 'new-phone'] => const NewPhoneScreen(),
      _ => null,
    };
  }
}
