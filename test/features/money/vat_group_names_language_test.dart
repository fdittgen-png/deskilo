// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4078 — on the VAT page the names of the groups are the app's own words:
// they follow the interface's language, whatever the country's data says.
// What stays in the country's own words is the data: a rate's label and the
// example that follows a group's name come from the tax reference rows of
// that country (`rate`, `group_example`), not from the app's dictionary.
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/features/money/domain/vat_catalogue.dart';
import 'package:deskilo/features/money/presentation/widgets/vat_rate_editor.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

void main() {
  for (final language in const ['de', 'fr', 'en']) {
    testWidgets('in $language the group names above the examples are the '
        "interface's", (tester) async {
      final l10n = await AppLocalizations.delegate.load(Locale(language));
      final names = {
        'standard': l10n.vatGroupStandard,
        'intermediate': l10n.vatGroupIntermediate,
        'reduced': l10n.vatGroupReduced,
        'super_reduced': l10n.vatGroupSuperReduced,
        'zero': l10n.vatGroupZero,
        'exempt': l10n.vatGroupExempt,
        'not_subject': l10n.vatGroupNotSubject,
        'deposit': l10n.vatGroupDeposit,
        'excise': l10n.vatGroupExcise,
      };
      final examples = vatGroupExamples('FR');
      expect(examples, isNotEmpty, reason: 'the country has examples');
      await pumpApp(
        tester,
        const Scaffold(
          body: SingleChildScrollView(
            child: VatGroupExamples(countryCode: 'FR'),
          ),
        ),
        locale: Locale(language),
        size: const Size(390, 1600),
      );
      await tester.pump();
      for (final e in examples) {
        expect(
          find.text('${names[e.group.wire]} — ${e.example}'),
          findsOneWidget,
          reason: '${e.group.wire} in $language',
        );
      }
    });
  }

  /// One row of the list, as the VAT page builds it.
  Future<VatRateDraft> pumpRow(WidgetTester tester, VatRate rate, String language, {bool groupsOn = true}) async {
    final draft = VatRateDraft(rate, locale: language);
    addTearDown(draft.dispose);
    await pumpApp(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          child: VatRateRow(
            index: 0,
            draft: draft,
            isDefault: false,
            options: (groupsOn: groupsOn, historyOn: false),
            actions: VatRateRowActions(onGroup: (_) {}, onChangeByLaw: () {}, onDefault: () {}, onRemove: () {}),
          ),
        ),
      ),
      locale: Locale(language),
      size: const Size(390, 800),
    );
    await tester.pump();
    return draft;
  }

  const stored = VatRate(label: 'Intermédiaire 10 %', percent: 10, groupKey: 'intermediate');
  final title = find.byKey(const ValueKey('vat-rate-title-0'));
  final onDocuments = find.byKey(const ValueKey('vat-rate-on-documents-0'));

  for (final (language, group, documents) in const [
    ('en', 'Intermediate', 'On documents: '),
    ('de', 'Zwischensatz', 'Auf Dokumenten: '),
    ('fr', 'Intermédiaire', 'Sur les documents : '),
    ('es', 'Intermedio', 'En los documentos: '),
    ('it', 'Intermedia', 'Sui documenti: '),
  ]) {
    testWidgets('in $language a rate reads by its group, with the stored name below', (tester) async {
      final l10n = await AppLocalizations.delegate.load(Locale(language));
      expect(l10n.vatGroupIntermediate, group);
      final draft = await pumpRow(tester, stored, language);
      expect(tester.widget<Text>(title).data, '$group · ${appFormatOf(tester.element(title)).ratePercent(10)}');
      expect(tester.widget<Text>(onDocuments).data, '${documents}Intermédiaire 10 %');
      expect(draft.label.text, 'Intermédiaire 10 %', reason: 'what is stored and printed stays as it is');
    });
  }

  testWidgets('a rate whose group is not known keeps its stored name alone', (tester) async {
    await pumpRow(tester, const VatRate(label: 'Sondersatz 13 %', percent: 13, groupKey: 'something_new'), 'en');
    expect(title, findsNothing);
    expect(onDocuments, findsNothing);
    expect(find.text('Sondersatz 13 %'), findsOneWidget);
  });

  testWidgets('with the groups switched off no group is claimed', (tester) async {
    await pumpRow(tester, stored, 'en', groupsOn: false);
    expect(title, findsNothing);
    expect(onDocuments, findsNothing);
    expect(find.text('Intermédiaire 10 %'), findsOneWidget);
  });

  testWidgets('a rate nobody has filled in yet has no title', (tester) async {
    await pumpRow(tester, const VatRate(label: '', percent: 0), 'en');
    expect(title, findsNothing);
  });
}
