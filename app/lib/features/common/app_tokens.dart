import 'package:flutter/material.dart';

import 'package:strakalari_core/strakalari_core.dart' as core;

import '../../shell/theme.dart';

// Single token table (`Tokens` in shell/theme.dart); `AppTokens` is an alias
// so feature views and tests share the same values.
export '../../shell/theme.dart' show Tokens, monospaceFontFallback, statusColor;

typedef AppTokens = Tokens;

/// Applies [alpha] opacity to [color] using half-to-even rounding.
Color tintColor(Color color, double alpha) {
  final a = core.roundHalfEvenToInt(alpha.clamp(0.0, 1.0) * 255);
  return Color.fromARGB(
    a,
    (color.r * 255).round().clamp(0, 255),
    (color.g * 255).round().clamp(0, 255),
    (color.b * 255).round().clamp(0, 255),
  );
}

/// The token set of the running theme (light or dark).
Tokens tokensOf(BuildContext context) =>
    Tokens.of(Theme.of(context).brightness);
