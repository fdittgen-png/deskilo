// PROBE: which shipped bodies hold a loop inside columns (:::), and what a long list does to them in a release build.
import 'package:deskilo/features/money/domain/report_kind.dart';
import 'package:deskilo/features/money/presentation/report_defaults.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('fences', () {
    final l10n = AppLocalizationsEn();
    for (final kind in reportKinds()) {
      for (final preset in presetsForDoc(kind.id, l10n)) {
        final b = preset.bands;
        for (final (band, text) in [('header', b.header), ('body', b.body), ('footer', b.footer)]) {
          for (final m in RegExp(r'^:::$([\s\S]*?)^:::$', multiLine: true).allMatches(text)) {
            final loops = RegExp(r'\{% for (\w+ in \w+)').allMatches(m[1]!).map((x) => x[1]).toList();
            // ignore: avoid_print
            if (loops.isNotEmpty) print('FENCE ${kind.id}/${preset.id}/$band: $loops');
          }
        }
      }
    }
  });
}
