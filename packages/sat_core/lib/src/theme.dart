import 'package:flutter/material.dart';

const satGreen = Color(0xFF1B8E3E);

ThemeData satTheme({Brightness brightness = Brightness.light}) {
  final scheme =
      ColorScheme.fromSeed(seedColor: satGreen, brightness: brightness);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
      isDense: true,
    ),
  );
}
