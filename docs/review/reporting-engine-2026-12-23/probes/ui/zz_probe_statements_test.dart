// PROBE: which statements the shipped bands print and the standard letter does not, and the other way round.
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/report_kind.dart';
import 'package:deskilo/features/money/presentation/report_defaults.dart';
import 'package:deskilo/features/money/presentation/report_layout_defaults.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

Set<String> names(String s) => {
  for (final m in RegExp(r'\{\{-?\s*([a-z_]+(?:\.[a-z_]+)?)').allMatches(s)) m[1]!,
};

void main() {
  test('statements', () {
    final l10n = AppLocalizationsEn();
    for (final kind in reportKinds()) {
      final bands = defaultBandsForDoc(kind.id, l10n);
      final printed = resolveLayoutXmlFor(
        template: InvoicePdfTemplate.empty,
        kindId: kind.id,
        letterStandard: true,
        l10n: l10n,
      );
      if (printed == null) {
        // ignore: avoid_print
        print('${kind.id}: no standard letter');
        continue;
      }
      final inBands = names('${bands.header}\n${bands.continuation}\n${bands.body}\n${bands.footer}');
      final inLetter = names(printed);
      // ignore: avoid_print
      print('${kind.id}: bands only ${(inBands.difference(inLetter).toList()..sort())} | letter only ${(inLetter.difference(inBands).toList()..sort())} | markup ${printed.contains('<markup>')}');
    }
  });
}
