// The colour pairs of the app theme, measured directly (NFR-15, #172): text
// colour on its background must reach 4.5:1 (WCAG 2.1 AA), in the light and
// the dark theme. The screen-level check in test/accessibility reads pixels
// of a screenshot; this one reads the theme, so it cannot be misled by the
// way the screenshot is matched to the layout.
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/core/theme/app_theme.dart';

/// The WCAG contrast ratio of two colours, 1 to 21.
double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  for (final entry in {
    'light': AppTheme.light(),
    'dark': AppTheme.dark(),
  }.entries) {
    final scheme = entry.value.colorScheme;
    final pairs = <String, (Color, Color)>{
      'onSurface on surface': (scheme.onSurface, scheme.surface),
      'onSurfaceVariant on surface': (scheme.onSurfaceVariant, scheme.surface),
      'primary on surface (text buttons, links)': (
        scheme.primary,
        scheme.surface,
      ),
      'onPrimary on primary (filled buttons)': (
        scheme.onPrimary,
        scheme.primary,
      ),
      'onPrimaryContainer on primaryContainer (floating button)': (
        scheme.onPrimaryContainer,
        scheme.primaryContainer,
      ),
      'onSecondaryContainer on secondaryContainer (offline banner)': (
        scheme.onSecondaryContainer,
        scheme.secondaryContainer,
      ),
      'onErrorContainer on errorContainer': (
        scheme.onErrorContainer,
        scheme.errorContainer,
      ),
      'error on surface (error text)': (scheme.error, scheme.surface),
    };
    for (final pair in pairs.entries) {
      test('${entry.key}: ${pair.key} is at least 4.5:1', () {
        final ratio = contrastRatio(pair.value.$1, pair.value.$2);
        expect(ratio, greaterThanOrEqualTo(4.5), reason: '$ratio');
      });
    }
  }

  test('the helper measures like WCAG: black on white is 21:1', () {
    expect(contrastRatio(Colors.black, Colors.white), closeTo(21, 0.01));
    expect(contrastRatio(Colors.white, Colors.white), closeTo(1, 0.001));
  });

  test('the pair that the screen check once mixed up is far apart: the '
      'floating button green and the Home background are fine on their own '
      '(#172)', () {
    final scheme = AppTheme.light().colorScheme;
    // 1.23:1 was the pale green of the floating button against the page
    // background: that pair is never text on background in this app.
    expect(contrastRatio(scheme.primaryContainer, scheme.surface), lessThan(2));
    expect(contrastRatio(scheme.onSurface, scheme.surface), greaterThan(12));
  });
}
