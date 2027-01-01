// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An invoice without a title is called by what was sold, never by the day the server writes in its title: "Room rental ·
// 13 May 2026", not "2026-05-13 · 13 May 2026". Without the text of a line it is an invoice, in one word; its number and
// its date stand beside it once. A month and a title of its own stay as they are, and the calendar of a person says a month
// in words and never the bare day. Checked on My invoices at a phone and at a desk width in the five languages.
import 'package:deskilo/features/me/domain/me_calendar.dart';
import 'package:deskilo/features/me/presentation/me_calendar_style.dart';
import 'package:deskilo/features/money/domain/period_label.dart' show monthLabelOf;
import 'package:deskilo/features/money/presentation/widgets/invoice_overview.dart';
import 'package:deskilo/features/money/presentation/widgets/my_invoices_list.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

Invoice _invoice(String id, {required String title, String? period, List<InvoiceLine> lines = const []}) => Invoice(
  id: id,
  workspaceId: 'ws-1',
  memberId: 'member-1',
  number: 'F-$id',
  issuedAt: DateTime.utc(2026, 5, 13, 10),
  period: period,
  title: title,
  lines: lines,
  totalCents: 1000,
  currency: 'EUR',
  memberName: 'Anna',
  memberAddress: '',
  workspaceName: 'Space',
  workspaceAddress: '',
  issuerName: '',
  signature: '',
);

/// Two lines sold on one day, a line without a text, a month, and a title somebody wrote.
final _invoices = [
  _invoice('sold', title: '2026-05-13', lines: const [InvoiceLine(label: '', amountCents: 0), InvoiceLine(label: 'Room rental', amountCents: 900), InvoiceLine(label: 'Coffee', amountCents: 100)]),
  _invoice('bare', title: '2026-05-13', lines: const [InvoiceLine(label: '', amountCents: 1000)]),
  _invoice('month', title: '2026-04', period: '2026-04'),
  _invoice('titled', title: 'Summer party'),
];

MeCalendarItem _date(MeCalendarKind kind, String title, {String? number}) =>
    MeCalendarItem(kind: kind, id: 'i', key: 'i', businessId: 'ws-1', business: 'Space', member: true, at: DateTime(2026, 5, 13), title: title, number: number);

void main() {
  for (final size in [const Size(390, 844), const Size(1280, 900)]) {
    for (final locale in AppLocalizations.supportedLocales) {
      testWidgets('My invoices at ${size.width.toInt()} px in $locale', (tester) async {
        final l10n = lookupAppLocalizations(locale);
        final desk = size.width > 600;
        await pumpApp(
          tester,
          Scaffold(
            body: desk
                ? const MyInvoicesTable(memberId: 'member-1')
                : const SingleChildScrollView(
                    child: MyInvoicesList(
                      memberId: 'member-1',
                      exposure: InvoiceExposure(open: [], overdue: [], dueCents: 0, currency: 'EUR', termDays: 30),
                    ),
                  ),
          ),
          size: size,
          locale: locale,
          overrides: [
            ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace()),
            invoicesProvider.overrideWith((ref) async => _invoices),
          ],
        );
        await tester.pumpAndSettle();
        // on the desk what a row says, not the names of its columns
        final texts = desk ? find.descendant(of: find.byKey(const ValueKey('records-rows')), matching: find.byType(Text)) : find.byType(Text);
        final said = [for (final t in tester.widgetList<Text>(texts)) t.data ?? ''];
        expect(said.where((t) => t.contains('2026-')), isEmpty, reason: 'no day and no month as the server writes it');
        for (final called in ['Room rental', l10n.invoicePdfTitle, monthLabelOf('$locale', '2026-04'), 'Summer party']) {
          expect(said.where((t) => desk ? t == called : t.startsWith('$called · ')), hasLength(1), reason: called);
        }
        expect(tester.takeException(), isNull);
      });

      test('the calendar of a person in $locale', () async {
        await initializeDateFormatting();
        final l10n = lookupAppLocalizations(locale);
        for (final kind in [MeCalendarKind.invoice, MeCalendarKind.invoiceDue, MeCalendarKind.reminder]) {
          expect(meCalendarTitleOf(l10n, _date(kind, '2026-05-13', number: 'F-12')), 'F-12');
          expect(meCalendarTitleOf(l10n, _date(kind, '2026-05-13')), meCalendarItemKind(l10n, _date(kind, '')));
          expect(meCalendarTitleOf(l10n, _date(kind, '2026-04')), monthLabelOf('$locale', '2026-04'));
          expect(meCalendarTitleOf(l10n, _date(kind, 'Summer party')), 'Summer party');
        }
        expect(meCalendarTitleOf(l10n, _date(MeCalendarKind.meeting, '2026-05-13')), '2026-05-13', reason: 'a meeting is called what its host wrote');
      });
    }
  }
}
