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
}
