import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/preview/memory_collection_file.dart';
import 'package:mukihylly/preview/preview_config.dart';

import '../helpers/fake_catalog.dart';

void main() {
  test('no parameters give the light theme, English and some owned mugs', () {
    final config = PreviewConfig.fromQuery(const {});
    expect(config.settings.theme, ThemeSetting.light);
    expect(config.settings.language, 'en');
    expect(config.owned, PreviewOwned.some);
  });

  test('parameters set the theme, language, scene and unlocks', () {
    final config = PreviewConfig.fromQuery(const {
      'theme': 'dark',
      'lang': 'nb',
      'scene': 'meadow',
      'unlocked': '1',
      'owned': 'all',
    });
    expect(config.settings.theme, ThemeSetting.dark);
    expect(config.settings.language, 'nb');
    expect(config.settings.scenery, 'meadow');
    expect(config.settings.unlockedScenes, isNotEmpty);
    expect(config.owned, PreviewOwned.all);
  });

  test('pack=local turns the local pack on, nothing else does', () {
    expect(PreviewConfig.fromQuery(const {}).localPack, isFalse);
    expect(PreviewConfig.fromQuery(const {'pack': 'x'}).localPack, isFalse);
    expect(PreviewConfig.fromQuery(const {'pack': 'local'}).localPack, isTrue);
  });

  test('a bad value falls back to the default', () {
    final config = PreviewConfig.fromQuery(const {
      'theme': 'purple',
      'owned': 'lots',
    });
    expect(config.settings.theme, ThemeSetting.light);
    expect(config.owned, PreviewOwned.some);
  });

  test('owned=none, some and all seed the sample catalog', () {
    final catalog = sampleCatalog();
    int owned(PreviewOwned how) =>
        PreviewConfig(owned: how)
            .entries(catalog)
            .values
            .where((e) => e.mark == Mark.owned)
            .length;
    expect(owned(PreviewOwned.none), 0);
    expect(owned(PreviewOwned.some), 5);
    expect(owned(PreviewOwned.all), catalog.mugs.length);
  });

  test('the memory file keeps text and never touches a folder', () async {
    final file = MemoryCollectionFile();
    expect(await file.read(), isNull);
    await file.write('{}');
    expect(await file.read(), '{}');
    await file.keepBad();
    expect(await file.read(), isNull);
  });

  test('turn, t and scroll freeze a page change and start scrolled', () {
    final none = PreviewConfig.fromQuery(const {});
    expect(none.turnFrom, isNull);
    expect(none.scroll, 0);
    expect(none.motion, MotionSetting.reduced);
    expect(none.clear, ClearSetting.normal);
    final clear = PreviewConfig.fromQuery(const {'clear': 'clear'});
    expect(clear.clear, ClearSetting.clear);
    final frozen = PreviewConfig.fromQuery(const {
      'turn': 'shelf',
      't': '0.45',
      'scroll': '180',
    });
    expect(frozen.turnFrom, 0);
    expect(frozen.turnT, 0.45);
    expect(frozen.scroll, 180);
    // A frozen change needs the motion on.
    expect(frozen.motion, MotionSetting.full);
    expect(PreviewConfig.fromQuery(const {'turn': '2'}).turnFrom, 2);
    expect(PreviewConfig.fromQuery(const {'turn': 'nope'}).turnFrom, isNull);
    expect(
      PreviewConfig.fromQuery(const {'turn': '1', 'motion': 'reduced'}).motion,
      MotionSetting.reduced,
    );
  });
}
