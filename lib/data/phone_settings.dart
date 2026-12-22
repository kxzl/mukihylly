import 'package:flutter/services.dart';

/// The app's own call into Android's settings (see `MainActivity`).
const MethodChannel phoneSettingsChannel = MethodChannel(
  'dev.example.mukihylly/phone_settings',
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
