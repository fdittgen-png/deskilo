// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every kind of activity on offer has a name of its own in the five languages, and the list groups them by family.
import 'package:deskilo/features/workspace/domain/session_variants.g.dart';
import 'package:deskilo/features/workspace/presentation/session_variant_names.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final language in ['en', 'fr', 'de', 'es', 'it']) {
    test('every active kind has a name in $language, no two the same', () async {
      final l10n = await AppLocalizations.delegate.load(Locale(language));
      final names = <String>[];
      for (final MapEntry(key: code, value: variant) in sessionVariants.entries) {
        if (!variant.active) continue;
        final name = sessionVariantName(l10n, code);
        expect(name?.trim(), isNotEmpty, reason: code);
        names.add(name!);
      }
      expect(names.toSet(), hasLength(names.length));
    });
  }

  test('the list offers each active kind once: studio, practice and salon, each before the kinds like it', () async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final choices = sessionVariantChoices(l10n);
    expect({for (final c in choices) c.code}, {for (final e in sessionVariants.entries) if (e.value.active) e.key});
    final families = [for (final c in choices) c.family];
    expect(families.toSet().toList(), ['studio', 'practice', 'salon']);
    expect(families, [...families]..sort((a, b) => ['studio', 'practice', 'salon'].indexOf(a) - ['studio', 'practice', 'salon'].indexOf(b)));
    for (final family in ['studio', 'practice', 'salon']) {
      expect(choices.firstWhere((c) => c.family == family).code, family);
    }
  });

  test('a kind the app does not know has no name', () async {
    expect(sessionVariantName(await AppLocalizations.delegate.load(const Locale('en')), 'falconry'), isNull);
  });
}
