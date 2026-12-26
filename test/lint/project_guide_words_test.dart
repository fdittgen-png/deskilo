// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The user guide tells how the work of a project is chosen, invoiced and closed. It names the buttons and fields a person
// presses for it; this holds these names to the app's own texts in every language, so that a renamed button fails here.
import 'dart:io';
import 'dart:ui';

import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

const _anchor = '<!-- anchor: user.invoicing.projects -->';

/// The guide's section on running a customer project in [language].
String _section(String language) {
  final chapter = File('docs/guide/user/08-owner-tax-invoicing.$language.md').readAsStringSync();
  final from = chapter.indexOf(_anchor);
  expect(from, isNonNegative, reason: 'the section on projects moved');
  return chapter.substring(from + _anchor.length).split('<!-- anchor: ').first;
}

void main() {
  for (final locale in AppLocalizations.supportedLocales) {
    final language = locale.languageCode;
    test('the guide names what a person presses to invoice and close a project ($language)', () {
      final l10n = lookupAppLocalizations(locale);
      final section = _section(language);
      final names = [
        l10n.projectsInvoice,
        l10n.projectsSalesPlanned,
        l10n.purchaseOrderColumnTotal,
        l10n.standaloneInvoiceServiceDate,
        l10n.projectsCreateDraft,
        l10n.permManagePurchases,
        l10n.projectsNotBillable,
        l10n.projectsBillable,
        l10n.standaloneInvoiceLineGoods,
        l10n.projectsClose,
        l10n.bankReopenConfirm,
      ];
      expect([
        for (final name in names)
          if (!section.contains('**$name**')) name,
      ], isEmpty);
    });
  }

  test('French has one verb for closing a project', () {
    final l10n = lookupAppLocalizations(const Locale('fr'));
    final texts = [
      l10n.projectsClose,
      l10n.projectsCloseTitle,
      l10n.projectsClosedNow,
      l10n.projectsClosedOn('1'),
      l10n.projectsOpenWork(1, 0),
      l10n.orderProjectClosed,
    ];
    expect([
      for (final text in texts)
        if (!text.toLowerCase().contains('clôtur')) text,
    ], isEmpty);
  });
}
