import 'package:flutter/material.dart';

ThemeData buildTheme() => ThemeData(
      useMaterial3: true,
      colorSchemeSeed: const Color(0xFF1F7A6D),
      inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
    );
