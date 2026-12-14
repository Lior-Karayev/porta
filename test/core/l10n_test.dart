import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart' show Bidi;
import 'package:porta/core/l10n/l10n.dart';

void main() {
  test('Hebrew is the default (first) locale', () {
    expect(AppLocales.supported.first, AppLocales.hebrew);
  });

  test('Hebrew and English are supported', () {
    expect(
      AppLocales.supported.map((l) => l.languageCode),
      containsAll(['he', 'en']),
    );
  });

  test('Hebrew is a right-to-left language', () {
    expect(Bidi.isRtlLanguage('he'), isTrue);
  });
}
