// Flutter 3.50 deprecates this library in favour of the material_ui package.
// The issue allows no extra packages, so we keep the SDK import for now.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'theme/app_theme.dart';

/// The app name. Placeholder: one constant, change it here.
const String appName = 'Mukihylly';

/// Root widget. Starts straight into the empty home screen.
class MukihyllyApp extends StatelessWidget {
  const MukihyllyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const HomeScreen(),
    );
  }
}

/// Empty home screen: an app bar with the app name and nothing else.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(appBar: AppBar(title: const Text(appName)));
  }
}
