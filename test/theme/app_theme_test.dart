import 'dart:io';
import 'dart:math';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/screens/home_screen.dart';
import 'package:mukihylly/ui/widgets/sub_page.dart';

import '../helpers/fake_catalog.dart';

const String themeFile = 'lib/theme/app_theme.dart';

/// `path: match` for every hit of [pattern] in the Dart files under `lib/`.
List<String> scanLib(RegExp pattern, {String? except}) {
  final files = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart') && f.path != except);
  return [
    for (final file in files)
      for (final match in pattern.allMatches(file.readAsStringSync()))
        '${file.path}: ${match[0]}',
  ];
}

/// WCAG 2 contrast ratio of two opaque colours.
double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (max(la, lb) + 0.05) / (min(la, lb) + 0.05);
}

void main() {
  final theme = AppTheme.light;
  final themes = {'light': AppTheme.light, 'dark': AppTheme.dark};

  group('one theme file', () {
    final hardCoded = RegExp(
      r'Color\(0x|Colors\.|Color\.from|fontSize:|fontFamily',
    );

    test('no colour, font size or font name outside it', () {
      expect(scanLib(hardCoded, except: themeFile), isEmpty);
    });

    test('the scan does see the theme file', () {
      expect(scanLib(hardCoded), contains(startsWith('$themeFile: Color(0x')));
    });

    test('names the two bundled fonts, and only as AppFonts constants', () {
      final source = File(themeFile).readAsStringSync();
      expect(source, contains("hand = 'PatrickHand'"));
      expect(source, contains("body = 'Nunito'"));
      // A family name is typed once; the rest of the theme uses the constants.
      expect(RegExp(r"fontFamily: '").allMatches(source), isEmpty);
    });
  });

  for (final MapEntry(key: mode, value: theme) in themes.entries) {
    group('flat ($mode)', () {
      test('no box shadow, gradient or blur anywhere in lib/', () {
        final effects = RegExp(
          r'BoxShadow|boxShadow|Gradient|BackdropFilter|ImageFilter',
        );

        expect(scanLib(effects), isEmpty);
      });

      test('app bars and cards have no elevation', () {
        final colors = mode == 'light' ? AppColors.light : AppColors.dark;
        expect(theme.appBarTheme.backgroundColor, colors.paper);
        expect(theme.appBarTheme.elevation, 0);
        expect(theme.appBarTheme.scrolledUnderElevation, 0);
        expect(theme.cardTheme.elevation, 0);
      });

      test('buttons have no elevation in any state', () {
        final styles = [
          theme.elevatedButtonTheme.style,
          theme.filledButtonTheme.style,
          theme.outlinedButtonTheme.style,
          theme.textButtonTheme.style,
          theme.iconButtonTheme.style,
        ];
        final states = <Set<WidgetState>>[
          {},
          for (final state in WidgetState.values) {state},
        ];

        for (final style in styles) {
          for (final state in states) {
            expect(style?.elevation?.resolve(state), 0, reason: '$state');
          }
        }
        final fab = theme.floatingActionButtonTheme;
        expect([
          fab.elevation,
          fab.focusElevation,
          fab.hoverElevation,
          fab.highlightElevation,
          fab.disabledElevation,
        ], everyElement(0));
      });

      test('other raised surfaces have no elevation and no shadow colour', () {
        expect([
          theme.chipTheme.elevation,
          theme.chipTheme.pressElevation,
          theme.dialogTheme.elevation,
          theme.bottomSheetTheme.elevation,
          theme.bottomSheetTheme.modalElevation,
          theme.snackBarTheme.elevation,
          theme.popupMenuTheme.elevation,
        ], everyElement(0));
        expect(theme.shadowColor, AppColors.transparent);
        expect(theme.colorScheme.shadow, AppColors.transparent);
      });
    });

    test('disabled ink is dimmer than body ink, but still visible ($mode)', () {
      final colors = mode == 'light' ? AppColors.light : AppColors.dark;
      final paper = theme.scaffoldBackgroundColor;
      // Disabled controls are exempt from the 4.5:1 rule. The floor only
      // keeps a disabled stepper glyph visible on the paper.
      expect(contrast(colors.inkDisabled, paper), greaterThanOrEqualTo(1.4));
      expect(
        contrast(colors.inkDisabled, paper),
        lessThan(contrast(colors.inkSoft, paper)),
      );
    });

    group('contrast is at least 4.5:1 ($mode)', () {
      final colors = theme.colorScheme;
      test('for text styles on the background and on cards', () {
        final text = theme.textTheme;
        final styles = {
          'headlineSmall': text.headlineSmall,
          'titleLarge': text.titleLarge,
          'titleMedium': text.titleMedium,
          'bodyLarge': text.bodyLarge,
          'bodyMedium': text.bodyMedium,
          'bodySmall': text.bodySmall,
          'labelLarge': text.labelLarge,
        };
        final backgrounds = [
          theme.scaffoldBackgroundColor,
          theme.cardTheme.color!,
        ];

        for (final MapEntry(:key, :value) in styles.entries) {
          for (final background in backgrounds) {
            expect(
              contrast(value!.color!, background),
              greaterThanOrEqualTo(4.5),
              reason: '$key on $background',
            );
          }
        }
      });

      test('for the colour scheme pairs, app bar and action button', () {
        final fab = theme.floatingActionButtonTheme;
        final appBar = theme.appBarTheme;
        final pairs = {
          'surface': (colors.onSurface, colors.surface),
          'surface variant': (colors.onSurfaceVariant, colors.surface),
          'container': (
            colors.onSurfaceVariant,
            colors.surfaceContainerHighest,
          ),
          'primary': (colors.onPrimary, colors.primary),
          // Cottage red as text on night paper is about 2.8:1, so dark
          // text buttons use ink instead (see AppTheme).
          if (mode == 'light')
            'primary as text': (colors.primary, colors.surface),
          'primary container': (
            colors.onPrimaryContainer,
            colors.primaryContainer,
          ),
          'secondary': (colors.onSecondary, colors.secondary),
          'secondary container': (
            colors.onSecondaryContainer,
            colors.secondaryContainer,
          ),
          'tertiary': (colors.onTertiary, colors.tertiary),
          'tertiary container': (
            colors.onTertiaryContainer,
            colors.tertiaryContainer,
          ),
          'error': (colors.onError, colors.error),
          'error as text': (colors.error, colors.surface),
          'error container': (colors.onErrorContainer, colors.errorContainer),
          'inverse': (colors.onInverseSurface, colors.inverseSurface),
          'inverse action': (colors.inversePrimary, colors.inverseSurface),
          'app bar': (appBar.foregroundColor!, appBar.backgroundColor!),
          'app bar title': (
            appBar.titleTextStyle!.color!,
            appBar.backgroundColor!,
          ),
          'action button': (fab.foregroundColor!, fab.backgroundColor!),
        };

        // TODO(design): ink on lavender is about 4.2:1, under the 4.5:1 body
        // rule (prototype README). Only used for 14 to 15 px bold labels.
        const floors = {'secondary': 4.0};
        for (final MapEntry(key: name, value: (text, background))
            in pairs.entries) {
          expect(
            contrast(text, background),
            greaterThanOrEqualTo(floors[name] ?? 4.5),
            reason: name,
          );
        }
      });

      test('for the label of a selected and an unselected chip', () {
        final chip = theme.chipTheme;
        final label = chip.labelStyle!.color!;
        const selected = {WidgetState.selected};
        final colors = mode == 'light' ? AppColors.light : AppColors.dark;
        // Owner decision (2026-12-08): selected chips are dark ink on lavender
        // in both themes. Ink on lavender is 4.2:1 in light, a little under the
        // 4.5:1 body rule, accepted for these bold labels.
        expect(chip.selectedColor, colors.lavender);
        expect(
          WidgetStateProperty.resolveAs<Color>(label, selected),
          colors.inkFixed,
        );
        expect(
          contrast(
            WidgetStateProperty.resolveAs<Color>(label, selected),
            chip.selectedColor!,
          ),
          greaterThanOrEqualTo(4.0),
          reason: 'selected chip',
        );
        expect(
          contrast(
            WidgetStateProperty.resolveAs<Color>(label, const {}),
            chip.backgroundColor!,
          ),
          greaterThanOrEqualTo(4.5),
          reason: 'unselected chip',
        );
      });
    });

    testWidgets('a selected ChoiceChip draws readable text ($mode)', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const Scaffold(
            body: ChoiceChip(label: Text('Chip'), selected: true),
          ),
        ),
      );
      final text = tester.widget<RichText>(
        find.descendant(
          of: find.byType(ChoiceChip),
          matching: find.byType(RichText),
        ),
      );
      final fill = theme.chipTheme.selectedColor!;
      final colors = mode == 'light' ? AppColors.light : AppColors.dark;
      expect(fill, colors.lavender);
      expect(text.text.style!.color, colors.inkFixed);
      expect(
        contrast(text.text.style!.color!, fill),
        greaterThanOrEqualTo(4.0),
      );
    });

    test('the error colour is the cottage red ($mode)', () {
      final colors = mode == 'light' ? AppColors.light : AppColors.dark;
      final scheme = theme.colorScheme;
      expect(scheme.error, colors.danger);
      if (mode == 'light') {
        expect(colors.danger, colors.cottage);
      } else {
        // Night paper needs a lifted cottage: same hue, lighter.
        final danger = HSLColor.fromColor(colors.danger);
        final cottage = HSLColor.fromColor(colors.cottage);
        expect(danger.hue, closeTo(cottage.hue, 8));
        expect(danger.lightness, greaterThan(cottage.lightness));
      }
      expect(contrast(scheme.onError, scheme.error), greaterThanOrEqualTo(4.5));
      expect(
        contrast(scheme.error, theme.scaffoldBackgroundColor),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrast(scheme.onErrorContainer, scheme.errorContainer),
        greaterThanOrEqualTo(4.5),
      );
    });
  }

  testWidgets('the home screen is drawn with the theme, flat', (tester) async {
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: sampleCatalog()),
        collection: fakeCollection(),
      ),
    );

    final context = tester.element(find.byType(HomeScreen));
    expect(Theme.of(context).scaffoldBackgroundColor, AppColors.light.paper);
    // Home is a page of the book: paper under a back wall with the scene
    // and a header of paper pieces, not an app bar.
    expect(
      find.descendant(
        of: find.byType(HomeScreen),
        matching: find.byType(BookPage),
      ),
      findsOneWidget,
    );
    final page = tester.widget<Scaffold>(
      find.descendant(
        of: find.byType(HomeScreen),
        matching: find.byType(Scaffold),
      ),
    );
    expect(page.backgroundColor, AppColors.light.paper);
    expect(page.appBar, isNull);
  });

  for (final MapEntry(key: mode, value: theme) in themes.entries) {
    testWidgets(
      'a SubPage is paper with a hanging sign and a sticker ($mode)',
      (tester) async {
        final colors = mode == 'light' ? AppColors.light : AppColors.dark;
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: const SubPage(title: 'Sub', body: SizedBox()),
          ),
        );
        expect(find.byType(AppBar), findsNothing);
        expect(find.byType(PaperPage), findsOneWidget);
        expect(find.byType(PencilSignTitle), findsOneWidget);
        expect(find.byType(PencilStickerButton), findsOneWidget);
        expect(
          tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          isNull,
        );
        expect(
          Theme.of(tester.element(find.byType(Scaffold)))
              .scaffoldBackgroundColor,
          colors.paper,
        );
      },
    );
  }

  test('the plate is card paper at 88 percent, flat', () {
    for (final colors in [AppColors.light, AppColors.dark]) {
      expect(colors.plate, colors.card.withValues(alpha: 0.88));
      expect(colors.plate.a, closeTo(0.88, 0.001));
    }
  });

  test('taps draw a plain ripple', () {
    expect(theme.splashFactory, InkRipple.splashFactory);
  });

  testWidgets('app bar content is readable on the bar', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: DefaultTabController(
          length: 2,
          child: Scaffold(
            appBar: AppBar(
              title: const Text('title'),
              actions: [
                IconButton(onPressed: () {}, icon: const Icon(Icons.search)),
                TextButton(onPressed: () {}, child: const Text('action')),
              ],
              bottom: const TabBar(
                tabs: [
                  Tab(text: 'selected'),
                  Tab(text: 'unselected'),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    final background = tester
        .widget<Material>(
          find
              .descendant(
                of: find.byType(AppBar),
                matching: find.byType(Material),
              )
              .first,
        )
        .color!;
    final content = {
      for (final label in ['title', 'action', 'selected', 'unselected'])
        label: find.text(label),
      'icon': find.byIcon(Icons.search),
    };
    for (final MapEntry(key: name, value: finder) in content.entries) {
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: finder, matching: find.byType(RichText)),
      );
      final color = Color.alphaBlend(paragraph.text.style!.color!, background);
      expect(
        contrast(color, background),
        greaterThanOrEqualTo(4.5),
        reason: '$name: $color on $background',
      );
    }

    // Dark status bar icons on the light bar (Android, then iOS).
    final overlay = tester
        .widget<AnnotatedRegion<SystemUiOverlayStyle>>(
          find.descendant(
            of: find.byType(AppBar),
            matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
          ),
        )
        .value;
    expect(overlay.statusBarIconBrightness, Brightness.dark);
    expect(overlay.statusBarBrightness, Brightness.light);
  });

  testWidgets('buttons and cards are drawn without elevation', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Column(
            children: [
              const Card(child: SizedBox.square(dimension: AppSpacing.xl)),
              ElevatedButton(onPressed: () {}, child: const Text('a')),
              FilledButton(onPressed: () {}, child: const Text('b')),
              OutlinedButton(onPressed: () {}, child: const Text('c')),
              TextButton(onPressed: () {}, child: const Text('d')),
            ],
          ),
          floatingActionButton: FloatingActionButton(onPressed: () {}),
        ),
      ),
    );

    final materials = tester.widgetList<Material>(find.byType(Material));
    expect(materials.length, greaterThanOrEqualTo(6));
    expect(materials.map((m) => m.elevation), everyElement(0));
  });
}
