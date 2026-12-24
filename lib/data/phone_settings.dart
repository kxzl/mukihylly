import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The app's own call into Android's settings (see `MainActivity`).
const MethodChannel phoneSettingsChannel = MethodChannel(
  'no.slob.mukihylly/phone_settings',
);

/// Opens the phone's settings page of this app. False when the phone cannot
/// (no such call, or no such page).
Future<bool> openPhoneSettings() async {
  try {
    return await phoneSettingsChannel.invokeMethod<bool>('openAppSettings') ??
        false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}

/// Set by tests that play the phone's answer: they run on a computer, where
/// there is nothing to ask.
@visibleForTesting
bool? debugAsksPhoneAboutNetwork;

/// True when the phone says that the connection it uses now may cost money
/// (mobile data, a hotspot). False when it is free, or the phone cannot say:
/// then nothing is asked.
Future<bool> isMeteredConnection() async {
  // Only Android answers.
  if (!(debugAsksPhoneAboutNetwork ?? (!kIsWeb && Platform.isAndroid))) {
    return false;
  }
  try {
    return await phoneSettingsChannel
            .invokeMethod<bool>('isActiveNetworkMetered')
            .timeout(const Duration(seconds: 1)) ??
        false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  } on TimeoutException {
    return false;
  }
}

/// How far Android's screen is turned from the way the device is built to
/// stand: 0, 90, 180 or 270 degrees. 0 where it cannot be read.
Future<int> readDisplayRotation() async {
  try {
    return await phoneSettingsChannel.invokeMethod<int>('displayRotation') ?? 0;
  } on PlatformException {
    return 0;
  } on MissingPluginException {
    return 0;
  }
}

/// Whether the phone's "High contrast text" is on, as last read. Flutter
/// tells of the other setting, the colour contrast of Android 14 and newer,
/// by itself (`MediaQuery.highContrast`), but not of this one.
final ValueNotifier<bool> phoneContrastText = ValueNotifier(false);

/// Reads [phoneContrastText] again. Android tells it from version 16; every
/// other phone leaves it false. Never throws.
Future<void> readPhoneContrastText() async {
  try {
    phoneContrastText.value =
        await phoneSettingsChannel.invokeMethod<bool>('highContrastText') ??
        false;
  } on PlatformException {
    phoneContrastText.value = false;
  } on MissingPluginException {
    phoneContrastText.value = false;
  }
}
