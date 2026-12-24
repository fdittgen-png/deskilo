// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A letter is never held back by the design the business made for it: own
// bands that are taller than a page give way to the shipped bands, which is
// said and traced under the kind of the letter. A reminder prints by the same
// answer as every other letter: its layout, its bands, the standard letter,
// the shipped bands.
import 'dart:typed_data';

import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/core/trace/trace_logger.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/dunning.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/report_kind.dart';
import 'package:deskilo/features/money/presentation/design_fallbacks.dart';
import 'package:deskilo/features/money/presentation/invoice_documents.dart';
import 'package:deskilo/features/money/presentation/report_kind_labels.dart';
import 'package:deskilo/features/money/presentation/report_layout_actions.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/payment_term_profile_providers.dart';import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pdf_text.dart';
import '../../helpers/pump_app.dart';

/// One row that no page is tall enough for.
final _tall = ReportBands(body: 'Label | ${List.filled(6000, 'word').join(' ')}');

/// A layout the engine prints, telling that it was the one used.
const _layout = '<report-layout><body><text>Layout of the letter</text></body></report-layout>';

/// A layout the engine refuses.
const _broken = '<report-layout><body><no-such-element/></body></report-layout>';

/// What stands beside the code a bank app pays from.
const _scan = 'Scan with your bank app';

/// What heads the standard letter of a first reminder, and no reminder on bands.
final _letterHeading = reportKindLabel(englishL10n, reportKindById('r1', reminderLevels: 1)!).toUpperCase();

/// The business, with an account to pay to; [standard] switches the standard
/// letter on, [layouts] the layouts at all.
Workspace _workspace({required bool standard, required bool layouts}) => Workspace(
  id: 'ws-1', name: 'Test Space', countryCode: 'FR', currencyCode: 'EUR',
  timezone: 'Europe/Paris', inviteCode: '', defaultLocale: 'en', environment: 'prod',
  paymentInstructions: const {'iban': 'FR76 3000 1007 9412 3456 7890 185'},
  featureFlags: {
    'invoicePdfTemplate': true, 'reportDesigner': true, 'invoicing': true,
    'reportLayouts': layouts, 'letterStandard': standard,
  },
);

/// The issued invoice the reminders are about.
final _invoice = Invoice(
  id: 'i1', workspaceId: 'ws-1', memberId: 'member-1', number: 'INV-2026-0042',
  issuedAt: DateTime(2026, 7, 31), title: '2026-07', period: '2026-07',
  lines: const [InvoiceLine(kind: 'adjustment', label: 'Desk', amountCents: 1000)],
  totalCents: 1000, currency: 'EUR', memberName: 'Ana Martin', memberAddress: '1 Rue Test, 34120 Pezenas',
  workspaceName: 'Test Space', workspaceAddress: '2 Place du Marche, 34120 Pezenas', issuerName: 'Flo',
  signature: 'f' * 64, documentLanguage: 'en', formatLocale: 'en',
);

/// The text of the document that [make] builds for a business with [template],
/// once everything a letter reads was read.
Future<String> _print(
  WidgetTester tester,
  InvoicePdfTemplate template,
  Future<List<int>> Function(BuildContext context, WidgetRef ref) make, {
  bool standard = false,
  bool layouts = true,
}) async {
  late (BuildContext, WidgetRef) page;
  await pumpApp(
    tester,
    Consumer(builder: (context, ref, _) {
      page = (context, ref);
      return const SizedBox();
    }),
    overrides: [
      ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace()),
      currentWorkspaceProvider.overrideWith((ref) async => _workspace(standard: standard, layouts: layouts)),
      invoicePdfTemplateProvider.overrideWith((ref) async => template),
      invoicesProvider.overrideWith((ref) async => [_invoice]),
      invoiceMatchesProvider.overrideWith((ref) async => const <String, InvoiceMatch>{}),
      dunningRulesProvider.overrideWith((ref) async => const DunningRules()),
      // the letterhead asks for the business's logo; it has none
      reportImagesProvider.overrideWith((ref) async => const []),
      reportImageBytesProvider.overrideWith((ref, name) async => null),
    ],
  );
  await tester.pumpAndSettle();
  final (context, ref) = page;
  await ref.read(currentWorkspaceProvider.future);
  await ref.read(invoicePdfTemplateProvider.future);
  await ref.read(invoicesProvider.future);
  await ref.read(invoiceMatchesProvider.future);
  await ref.read(dunningRulesProvider.future);
  await ref.read(documentPaymentTermProfilesProvider.future);
  await ref.read(workspaceMembersProvider.future);
  designFallbacks.take();
  final made = await tester.runAsync(() => make(context, ref));
  return pdfPageLines(Uint8List.fromList(made!)).join('\n');
}

/// The agreement of a person, the way every letter of the app is printed.
Future<List<int>> _agreement(BuildContext context, WidgetRef ref) async {
  const data = <String, Object?>{'member': 'Ana Martin', 'workspace': 'Test Space'};
  final made = await letterDocPdf(context, ref,
      report: renderLetterDoc(context, ref, docId: 'agreement', data: data),
      letter: const PrintedLetter(kind: 'agreement', title: 'Agreement Ana Martin'),
      layoutXml: letterLayoutXml(ref, docId: 'agreement', l10n: context.l10n),
      data: data);
  return made.bytes;
}

/// The first reminder of [_invoice].
Future<List<int>> _reminder(BuildContext context, WidgetRef ref) async =>
    (await buildReminderPdfFile(context, ref, _invoice, level: 1, reference: ActiveTaxReference.current)).bytes;

/// What the trace holds, line by line.
Iterable<String> get _traced => TraceLogger.instance.entries.map((entry) => entry.message);

void main() {
  testWidgets('own bands of a letter taller than a page give way to the shipped ones, said and traced by its kind',
      (tester) async {
    final text = await _print(tester, InvoicePdfTemplate(extraDocs: {'agreement': _tall}), _agreement);
    expect(text, allOf(contains('Ana Martin'), isNot(contains('word word'))));
    expect(designFallbacks.take(), isTrue);
    expect(_traced, contains(allOf(contains('agreement'), contains('is taller than a page'), contains('tooTall'))));
    expect(_traced, everyElement(isNot(contains('Ana'))));
  });

  testWidgets('a letter whose layout is refused and whose bands are too tall comes out on the shipped bands',
      (tester) async {
    final text = await _print(tester,
        InvoicePdfTemplate(layouts: const {'agreement': _broken}, extraDocs: {'agreement': _tall}), _agreement);
    expect(text, contains('Ana Martin'));
    expect(designFallbacks.take(), isTrue);
  });

  testWidgets('a reminder prints the layout made for it, with its payment code', (tester) async {
    final text = await _print(tester, const InvoicePdfTemplate(layouts: {'r1': _layout}), _reminder);
    expect(text, allOf(contains('Layout of the letter'), contains(_scan)));
    expect(designFallbacks.take(), isFalse);
  });

  testWidgets('a layout names where the payment code of a reminder stands', (tester) async {
    const placed = '<report-layout><body><text>{% if payment_code %}Pay here{% endif %}</text>'
        '<text>Layout of the letter</text></body></report-layout>';
    final text = await _print(tester, const InvoicePdfTemplate(layouts: {'r1': placed}), _reminder);
    expect(text, contains('Pay here'));
  });

  testWidgets('the standard letter prints a reminder nobody designed, with its payment code', (tester) async {
    final text = await _print(tester, InvoicePdfTemplate.empty, _reminder, standard: true);
    expect(text, allOf(contains('INV-2026-0042'), contains(_scan), contains(_letterHeading)));
    expect(designFallbacks.take(), isFalse);
  });

  testWidgets('own bands of a reminder stay when the standard letter is switched on', (tester) async {
    const own = InvoicePdfTemplate(reminders: [ReportBands(body: 'Bands of the reminder')]);
    expect(await _print(tester, own, _reminder, standard: true), contains('Bands of the reminder'));
    expect(designFallbacks.take(), isFalse);
  });

  testWidgets('without layouts switched on, a reminder prints its bands', (tester) async {
    final text = await _print(tester,
        const InvoicePdfTemplate(layouts: {'r1': _layout}, reminders: [ReportBands(body: 'Bands of the reminder')]),
        _reminder, layouts: false);
    expect(text, allOf(contains('Bands of the reminder'), isNot(contains('Layout of the letter'))));
  });

  testWidgets('a refused layout of a reminder is said and traced by its kind; the reminder comes out', (tester) async {
    final text = await _print(tester, const InvoicePdfTemplate(layouts: {'r1': _broken}), _reminder);
    expect(text, contains('INV-2026-0042'));
    expect(designFallbacks.take(), isTrue);
    expect(_traced, contains(contains('report layout for r1')));
    expect(_traced, everyElement(isNot(contains('Ana'))));
  });

  for (final (what, bands) in [('taller than a page', _tall), ('that do not render', const ReportBands(body: '{% if %}'))]) {
    testWidgets('own bands of a reminder $what give way to the shipped reminder, said once it is out', (tester) async {
      final text = await _print(tester, InvoicePdfTemplate(reminders: [bands]), _reminder);
      expect(text, allOf(contains('INV-2026-0042'), contains(_scan), isNot(contains(_letterHeading)), isNot(contains('word word'))));
      expect(designFallbacks.take(), isTrue);
    });
  }
}
