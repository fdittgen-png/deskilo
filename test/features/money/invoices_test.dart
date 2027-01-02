// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invoices (0060/0061/0062): an IMMUTABLE archive whose positions are
// DERIVED — the issue form is member + month + a read-only preview of
// what that month already tracked (subscription, overage, supplements,
// services, packages). Nothing is typed at issue time; an empty month
// cannot be invoiced. Correction stays: void + referencing replacement.
import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/realtime_invalidations.dart';
import 'package:deskilo/core/share/file_sharer.dart';
import 'package:deskilo/core/ui/form_sheet.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/fake_event_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/real_async.dart';
import '../../helpers/screens/invoices.dart';

/// True when the PDF paints something at 45° — the diagonal watermark.
/// Its text is font-encoded, so only the drawing operators can be read.
bool _isWatermarked(Uint8List bytes) {
  final raw = String.fromCharCodes(bytes);
  for (final match in RegExp(r'stream\r?\n').allMatches(raw)) {
    final end = raw.indexOf('endstream', match.end);
    if (end < 0) continue;
    try {
      final ops =
          String.fromCharCodes(zlib.decode(bytes.sublist(match.end, end)));
      if (RegExp(r'0\.707\d* 0\.707\d* -0\.707').hasMatch(ops)) return true;
    } on Object catch (_) {
      // Not a deflated stream (fonts, metadata).
    }
  }
  return false;
}

/// #3587 — an admin who reads every invoice but does not issue: the
/// archive with its member and month filters is theirs (an issuer's
/// closed invoices are the home's Paid list).
FakeWorkspaceRepository _reader() {
  final workspace = FakeWorkspaceRepository.withWorkspace();
  workspace.myMember =
      workspace.myMember.copyWith(isOwner: false, isAdmin: true);
  return workspace;
}

/// #3587 — the To do's "Invoice {month}" entry: the month's flow.
Future<void> openTheMonth(WidgetTester tester) async {
  await openInvoicingTodo(tester); // #4059
  final entry = find.byKey(const ValueKey('invoicing-todo-invoiceTheMonth'));
  await tester.ensureVisible(entry);
  await tester.tap(entry);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
      '#1916 an invoice whose essentials are missing says which, and cannot '
      'be issued until they are there', (tester) async {
    final money = DemoMoney()
      ..invoiceMissing = ['seller_address', 'buyer_name'];
    money.ledger.add(LedgerEntry(
      id: 'ledger-1',
      memberId: 'member-1',
      kind: LedgerKind.charge,
      category: LedgerCategory.service,
      amountCents: 450,
      description: 'Coffee ×3',
      period: currentTestPeriod(),
      createdAt: kTestNow,
    ));
    await pumpInvoices(tester, money: money);
    await tester.tap(find.byKey(const ValueKey('invoicing-new')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('invoice-member-dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Flo').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('invoice-period-next')));
    await tester.pumpAndSettle();

    final banner = find.byKey(const ValueKey('invoice-missing-essentials'));
    expect(banner, findsOneWidget);
    expect(
        find.descendant(
            of: banner,
            matching: find.textContaining('Complete these details before issuing')),
        findsOneWidget,
        reason: 'the banner titles the block the readiness decision names');
    expect(find.descendant(of: banner, matching: find.textContaining('postal address')),
        findsWidgets);
    expect(find.descendant(of: banner, matching: find.textContaining('name or company')),
        findsWidgets);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('invoice-submit')))
          .onPressed,
      isNull,
      reason: 'the server would refuse it, so the form does not offer it',
    );
    expect(money.invoices, isEmpty);

    // Complete → the same form issues, once.
    // Which explanation and when submit is offered: the table in
    // invoice_issue_readiness_test (#2603).
    money.invoiceMissing = const [];
    await tester.tap(find.byKey(const ValueKey('invoice-period-prev')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('invoice-period-next')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('invoice-missing-essentials')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('invoice-submit')));
    await tester.pumpAndSettle();
    expect(money.invoices, hasLength(1));
  });

  testWidgets(
      'the OWNER issues an invoice: member + month → the DERIVED preview '
      'shows the tracked positions and the issued invoice carries exactly '
      'those', (tester) async {
    final money = DemoMoney();
    // A consumed service AND a confirmed payment booked to the current
    // month join the statement's subscription + overage — the invoice
    // nets them into the solde (0063).
    money.ledger.add(LedgerEntry(
      id: 'ledger-1',
      memberId: 'member-1',
      kind: LedgerKind.charge,
      category: LedgerCategory.service,
      amountCents: 450,
      description: 'Coffee ×3',
      period: currentTestPeriod(),
      createdAt: kTestNow,
    ));
    money.ledger.add(LedgerEntry(
      id: 'ledger-2',
      memberId: 'member-1',
      kind: LedgerKind.credit,
      category: LedgerCategory.payment,
      amountCents: 10000,
      description: 'PayPal',
      period: currentTestPeriod(),
      createdAt: kTestNow,
    ));
    await pumpInvoices(tester, money: money);
    // #3587 — nothing issued yet: no line of any invoice on the home.
    await showInvoicesByInvoice(tester);
    final anyLine = find.byWidgetPredicate((w) =>
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('invoicing-row-'));
    expect(anyLine, findsNothing);

    await tester.tap(find.byKey(const ValueKey('invoicing-new')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('invoice-member-dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Flo').last);
    await tester.pumpAndSettle();
    // The sheet opens on the COMPLETED month — the billing moment. This
    // test is about the RUNNING month's tracked data, so step forward,
    // which is also where the "still running" warning belongs.
    await tester.tap(find.byKey(const ValueKey('invoice-period-next')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('invoice-running-month-banner')),
      findsOneWidget,
      reason: 'a month can only be invoiced once — say so before it ends',
    );

    // The read-only preview: subscription 50% (150.00), overage ×2
    // (16.00), the service line — and their total. No text fields.
    expect(find.textContaining(RegExp(r'^Subscription \w+ 50%$')), findsOneWidget);
    expect(find.textContaining('extra half-day'), findsOneWidget);
    expect(find.text('Coffee ×3'), findsOneWidget);
    expect(find.textContaining('Payment'), findsOneWidget,
        reason: 'the confirmed payment is a NEGATIVE position');
    expect(find.text('Balance due'), findsOneWidget,
        reason: 'the bottom line is the solde, not a charges total');
    expect(
      find.byKey(const ValueKey('invoice-preview-total')),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsNothing,
        reason: 'positions are derived — nothing is typed at issue time');

    await tester.tap(find.byKey(const ValueKey('invoice-submit')));
    await tester.pumpAndSettle();

    final invoice = money.invoices.single;
    expect(invoice.period, currentTestPeriod());
    expect(invoice.totalCents, 15000 + 1600 + 450 - 10000,
        reason: 'the invoice total IS the solde: consumptions minus '
            'payments');
    expect(invoice.lines.map((l) => l.kind),
        ['subscription', 'overage', 'service', 'payment']);
    expect(invoice.lines.last.amountCents, -10000);
    expect(invoice.number, startsWith('INV-'));
    expect(find.text('Invoice issued.'), findsOneWidget);
  });

  testWidgets(
      'an EMPTY month cannot be invoiced: the preview says so and Issue '
      'stays disabled', (tester) async {
    final money = DemoMoney();
    money.statement = money.statement.copyWith(
      feeCents: 0,
      overageCents: 0,
      extraHalfDays: 0,
    );
    await pumpInvoices(tester, money: money);

    await tester.tap(find.byKey(const ValueKey('invoicing-new')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('invoice-member-dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Flo').last);
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('invoice-preview-empty')),
      findsOneWidget,
    );
    final submit = tester.widget<FilledButton>(
        find.byKey(const ValueKey('invoice-submit')));
    expect(submit.onPressed, isNull,
        reason: 'nothing tracked = nothing to invoice');
    expect(money.invoices, isEmpty);
  });

  testWidgets(
      'the sheet opens on the COMPLETED month and the chevron re-derives '
      'the preview for the picked period', (tester) async {
    final money = DemoMoney();
    // Last month tracked nothing — and last month is where the sheet
    // lands, because that is the month whose numbers no longer move.
    final now = kTestNow;
    final prev = DateTime(now.year, now.month - 1);
    final prevPeriod =
        '${prev.year}-${prev.month.toString().padLeft(2, '0')}';
    money.statements[prevPeriod] = money.statement.copyWith(
      period: prevPeriod,
      feeCents: 0,
      overageCents: 0,
      extraHalfDays: 0,
    );
    await pumpInvoices(tester, money: money);

    await tester.tap(find.byKey(const ValueKey('invoicing-new')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('invoice-member-dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Flo').last);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('invoice-preview-empty')),
      findsOneWidget,
      reason: 'the default month is the completed one, which tracked '
          'nothing here',
    );
    expect(find.byKey(const ValueKey('invoice-running-month-banner')),
        findsNothing);

    await tester.tap(find.byKey(const ValueKey('invoice-period-next')));
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'^Subscription \w+ 50%$')), findsOneWidget,
        reason: 'the preview follows the picked month');
    // The current month cannot be exceeded.
    final next = tester.widget<IconButton>(
        find.byKey(const ValueKey('invoice-period-next')));
    expect(next.onPressed, isNull);
  });

  testWidgets(
      'download saves the signed PDF into Downloads under the invoice '
      'number', (tester) async {
    final saved = <({String name, Uint8List bytes})>[];
    final money = await pumpInvoices(
      tester,
      money: await seededMoney(),
      saver: ({required bytes, required fileName}) async {
        saved.add((name: fileName, bytes: bytes));
        return 'Download/$fileName';
      },
    );

    final invoice = money.invoices.single;
    // #3587 — an issuer downloads from the invoice's sheet (the row's
    // download button is the reader's archive, see the narrow-phone test).
    // Font assets and PDF assembly need real async to complete.
    // #874 — the letter-standard layout fetches its images and fonts
    // through providers, so the whole exit runs under real async.
    // #3587 R1-d — the invoice page's More → Download the PDF.
    await openInvoice(tester, invoice.id);
    await openInvoicePageMore(tester);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('invoice-more-download')));
      await tester.pump();
      await tester.pumpAndSettle();
    });

    expect(saved.single.name, 'inv-2026-0001.pdf');
    expect(String.fromCharCodes(saved.single.bytes.sublist(0, 5)), '%PDF-');
    expect(find.textContaining('Download/inv-2026-0001.pdf'), findsOneWidget);
  });

  testWidgets(
      'share hands the PDF to the system share sheet (mail, WhatsApp…) '
      'via the seam', (tester) async {
    final shared = <({String name, String mime, Uint8List bytes})>[];
    final money = await pumpInvoices(
      tester,
      money: await seededMoney(),
      sharer: ({required bytes, required fileName, required mimeType, text}) async {
        shared.add((name: fileName, mime: mimeType, bytes: bytes));
              return FileShareOutcome.sent;
      },
    );

    final invoice = money.invoices.single;
    // #3587 R1-d — the invoice page's More → Share the PDF.
    await openInvoice(tester, invoice.id);
    await openInvoicePageMore(tester);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('invoice-more-share')));
      await tester.pump();
    });
    await tester.pumpAndSettle();

    expect(shared.single.name, 'inv-2026-0001.pdf');
    expect(shared.single.mime, 'application/pdf');
    expect(String.fromCharCodes(shared.single.bytes.sublist(0, 5)), '%PDF-');
  });

  testWidgets(
      'the owner tags an invoice ERRONEOUS (0061): confirm → voided, '
      'struck through with the chip — the row stays in the archive',
      (tester) async {
    final money =
        await pumpInvoices(tester, money: await seededMoney(matched: false));
    final invoice = money.invoices.single;

    // 0068 — an invoice EN COURS is corrected; #3587 R1-d — from its
    // page's More → Corrections.
    await openInvoice(tester, invoice.id);
    await invoicePageMore(tester, 'invoice-more-cancel');
    expect(money.invoices.single.isVoided, isFalse);
    await tester.tap(find.byKey(const ValueKey('invoice-void-confirm')));
    await tester.pumpAndSettle();

    expect(money.invoices.single.isVoided, isTrue);
    expect(find.text('Invoice marked as erroneous.'), findsOneWidget);
    await closeInvoicePage(tester);
    final row = find.byKey(ValueKey('invoicing-row-${invoice.id}'));
    expect(row, findsNothing,
        reason: 'the voided invoice leaves the open invoices');
    // #3587 — the correction trail is on the Paid and closed list.
    await showPaidInvoices(tester);
    expect(row, findsOneWidget);
    expect(
      find.descendant(of: row, matching: find.text('Cancelled')),
      findsOneWidget,
      reason: 'the line says the invoice was cancelled',
    );
  });

  testWidgets(
      'REPLACE (0061/0062): the replacement RE-DERIVES the same month '
      'from the corrected data and references the erroneous invoice',
      (tester) async {
    final money = await seededMoney(matched: false);
    final wrong = money.invoices.single;
    // The underlying data was corrected since the wrong invoice: the
    // member's subscription fee changed.
    money.statement = money.statement.copyWith(feeCents: 20000);
    await pumpInvoices(tester, money: money);

    // #3587 R1-d — the open invoice's page, More → Corrections → Correct
    // with a replacement (the replaced one is voided with it, 0061).
    await openInvoice(tester, wrong.id);
    await invoicePageMore(tester, 'invoice-more-replace');

    // Prefilled member + month; banner names the replaced number; the
    // preview shows the RE-DERIVED positions.
    expect(
      find.byKey(const ValueKey('invoice-replaces-banner')),
      findsOneWidget,
    );
    // The issue sheet's preview (the page under it lists the old lines).
    expect(
      find.descendant(
        // #4058 — a task: whatever its container, the form is its shell.
        of: find.ancestor(
          of: find.byKey(const ValueKey('invoice-submit')),
          matching: find.byType(SheetShell),
        ),
        matching: find.textContaining(RegExp(r'^Subscription \w+ 50%$')),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('invoice-submit')));
    await tester.pumpAndSettle();

    expect(money.invoices, hasLength(2));
    final replacement =
        money.invoices.singleWhere((i) => i.id != wrong.id);
    final voided = money.invoices.singleWhere((i) => i.id == wrong.id);
    expect(replacement.replacesInvoiceId, wrong.id);
    expect(replacement.replacesNumber, wrong.number);
    expect(replacement.totalCents, 20000 + 1600,
        reason: 'the replacement carries the corrected derivation');
    expect(replacement.period, wrong.period);
    expect(voided.isVoided, isTrue);
    // The voided one goes to the closed list; the fresh replacement is
    // OPEN (unmatched, 0067) and shows on the open invoices.
    await closeInvoicePage(tester);
    await showPaidInvoices(tester);
    expect(find.byKey(ValueKey('invoicing-row-${wrong.id}')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('invoicing-filter-open')));
    await tester.pumpAndSettle();
    await showInvoicesByInvoice(tester);
    expect(find.byKey(ValueKey('invoicing-row-${replacement.id}')),
        findsOneWidget);
  });

  testWidgets(
      'a voided-and-replaced invoice offers NO issuer actions — its page '
      'keeps only the file exports (0066)', (tester) async {
    final money = await seededMoney();
    final replacementId = await money.invoiceCommands.createInvoice(
      workspaceId: 'ws-1',
      memberId: 'member-1',
      period: '2026-07',
      replacesId: 'inv-1',
    );
    await money.invoiceCommands.matchInvoice(
      invoiceId: replacementId,
      paymentLedgerId: money.seedPayment(
          'member-1',
          money.invoices
              .firstWhere((i) => i.id == replacementId)
              .totalCents),
      resolution: MatchResolution.exact,
    );
    await pumpInvoices(tester, money: money);

    // #3587 R1-d — the page: no main action, More keeps the document.
    Future<void> onlyTheDocument() async {
      expect(find.byKey(const ValueKey('invoice-page-remind')), findsNothing,
          reason: 'a closed invoice is not reminded');
      await openInvoicePageMore(tester);
      expect(find.byKey(const ValueKey('invoice-more-cancel')), findsNothing);
      expect(find.byKey(const ValueKey('invoice-more-replace')), findsNothing,
          reason: 'corrections form a chain, never a fork (0061)');
      expect(find.byKey(const ValueKey('invoice-more-hold')), findsNothing);
      expect(find.byKey(const ValueKey('invoice-more-download')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('invoice-more-einvoice')),
          findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    }

    await openInvoice(tester, 'inv-1');
    // The summary says which invoice replaced it, and opens it.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('invoice-page-replaced-by')),
        matching: find.textContaining('replaced by'),
      ),
      findsOneWidget,
    );
    await onlyTheDocument();
    // The MATCHED replacement is definitive (0068): its page also keeps
    // only the file exports.
    await openInvoice(tester, 'inv-2');
    await onlyTheDocument();
  });

  testWidgets(
      'a PLAIN member sees the archive (their own invoices) but no issue '
      'button', (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace();
    workspace.myMember =
        workspace.myMember.copyWith(isOwner: false, isAdmin: false);
    final money = await pumpInvoices(
      tester,
      money: await seededMoney(),
      workspace: workspace,
    );
    expect(
      find.byKey(ValueKey('invoice-${money.invoices.single.id}')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('invoicing-new')), findsNothing);
  });

  testWidgets('an admin WITHOUT the adminInvoicing delegation cannot issue',
      (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace();
    workspace.myMember =
        workspace.myMember.copyWith(isOwner: false, isAdmin: true);
    await pumpInvoices(tester, workspace: workspace);
    expect(find.byKey(const ValueKey('invoicing-new')), findsNothing);
  });

  testWidgets('an admin WITH the adminInvoicing delegation gets the button',
      (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace(
      featureFlags: const {'adminInvoicing': true},
    );
    workspace.myMember =
        workspace.myMember.copyWith(isOwner: false, isAdmin: true);
    await pumpInvoices(tester, workspace: workspace);
    expect(
      find.byKey(const ValueKey('invoicing-new')),
      findsOneWidget,
    );
  });
  testWidgets(
      'ARCHIVE FILTERS: member and month narrow the list; sort by month '
      'reorders it', (tester) async {
    final money = DemoMoney();
    // Flo: June + May; Ana (member-2): July — all matched (the archive
    // shows closed invoices, 0067).
    await money.invoiceCommands.createInvoice(
        workspaceId: 'ws-1', memberId: 'member-1', period: '2026-05');
    await money.invoiceCommands.createInvoice(
        workspaceId: 'ws-1', memberId: 'member-1', period: '2026-06');
    await money.invoiceCommands.createInvoice(
        workspaceId: 'ws-1', memberId: 'member-2', period: '2026-07');
    for (final invoice in List.of(money.invoices)) {
      await money.invoiceCommands.matchInvoice(
        invoiceId: invoice.id,
        paymentLedgerId:
            money.seedPayment(invoice.memberId, invoice.totalCents),
        resolution: MatchResolution.exact,
      );
    }
    await pumpInvoices(tester, money: money, workspace: _reader());

    expect(find.byType(ListTile), findsNWidgets(3));

    // Member filter → only Ana's invoice.
    await tester.tap(find.byKey(const ValueKey('invoice-filter-member')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ana').last);
    await tester.pumpAndSettle();
    expect(find.byType(ListTile), findsNWidgets(1));
    expect(find.textContaining('July 2026'), findsOneWidget,
        reason: 'rows read the month, never the raw 2026-07 period');

    // Back to all members, then filter by June.
    await tester.tap(find.byKey(const ValueKey('invoice-filter-member')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All members').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('invoice-filter-period')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('June 2026').last);
    await tester.pumpAndSettle();
    expect(find.byType(ListTile), findsNWidgets(1));
    expect(find.textContaining('June 2026 · Flo'), findsOneWidget,
        reason: 'the row names the month and the member');
    expect(find.byKey(const ValueKey('invoice-count')), findsOneWidget);

    // Clear the month filter; sort by month: newest invoiced month
    // first (July, June, May) regardless of issue order.
    await tester.tap(find.byKey(const ValueKey('invoice-filter-period')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All months').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('invoice-sort')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('invoice-sort-period')));
    await tester.pumpAndSettle();
    double rowY(String id) =>
        tester.getTopLeft(find.byKey(ValueKey('invoice-$id'))).dy;
    expect(rowY('inv-3'), lessThan(rowY('inv-2')),
        reason: 'July (inv-3) sorts above June (inv-2)');
    expect(rowY('inv-2'), lessThan(rowY('inv-1')),
        reason: 'June above May');
  });

  testWidgets(
      'a PLAIN member gets the month filter but no member filter (their '
      'archive is theirs alone)', (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace();
    workspace.myMember =
        workspace.myMember.copyWith(isOwner: false, isAdmin: false);
    await pumpInvoices(
      tester,
      money: await seededMoney(),
      workspace: workspace,
    );
    expect(
        find.byKey(const ValueKey('invoice-filter-member')), findsNothing);
    expect(
        find.byKey(const ValueKey('invoice-filter-period')), findsOneWidget);
    expect(find.byKey(const ValueKey('invoice-sort')), findsOneWidget);
  });
  testWidgets(
      'the DETAILED toggle (0064) snapshots the annex into the issued '
      'invoice', (tester) async {
    final money = DemoMoney();
    money.ledger.add(LedgerEntry(
      id: 'ledger-1',
      memberId: 'member-1',
      kind: LedgerKind.credit,
      category: LedgerCategory.payment,
      amountCents: 5000,
      description: 'PayPal',
      period: currentTestPeriod(),
      createdAt: kTestNow,
    ));
    money.attendanceSeed = const [
      InvoiceAttendance(
        startsAt: '2026-07-12T09:00',
        endsAt: '2026-07-12T13:00',
        space: 'A1 · Window desk',
        status: 'checked_in',
      ),
    ];
    await pumpInvoices(tester, money: money);

    await tester.tap(find.byKey(const ValueKey('invoicing-new')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('invoice-member-dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Flo').last);
    await tester.pumpAndSettle();
    // The seeded activity sits in the RUNNING month.
    await tester.tap(find.byKey(const ValueKey('invoice-period-next')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('invoice-detailed-switch')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('invoice-submit')));
    await tester.pumpAndSettle();

    final invoice = money.invoices.single;
    expect(invoice.detailed, isTrue);
    expect(invoice.detailLedger.single.label, 'PayPal');
    expect(invoice.detailLedger.single.amountCents, -5000,
        reason: 'annex credits are signed like the positions');
    expect(invoice.attendance.single.space, 'A1 · Window desk');
  });
  testWidgets(
      'REMINDER (0066): the owner records a reminder — the PDF goes to '
      'the share sheet with the message, and the row shows the badge',
      (tester) async {
    final shared = <({String name, String mime, String? text})>[];
    final seeded = await seededMoney(matched: false);
    // #3587 R1-d — past its term, so the page leads with the reminder.
    seeded.invoices[0] = seeded.invoices[0].copyWith(
      issuedAt: kTestNow.subtract(const Duration(days: 20)),
      // #4051 the due date frozen at issue moves with it
      dueOn: seeded.invoices[0].dueOn?.subtract(const Duration(days: 20)),
    );
    final money = await pumpInvoices(
      tester,
      money: seeded,
      sharer: ({required bytes, required fileName, required mimeType, text})
          async {
        shared.add((name: fileName, mime: mimeType, text: text));
              return FileShareOutcome.sent;
      },
    );
    final invoice = money.invoices.single;

    // 0068 — an invoice EN COURS is reminded; #3587 R1-d — from its
    // page's bottom bar.
    await openInvoice(tester, invoice.id);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('invoice-page-remind')));
      // #3742 — the reminder reads its rules and template first, then
      // builds, shares and records: let that real work finish.
      for (var i = 0; i < 200 && money.invoiceReminders[invoice.id] == null; i++) {
        await tester.pump();
        await Future<void>.delayed(Duration.zero);
      }
      if (money.invoiceReminders[invoice.id] == null) {
        fail('the reminder was not recorded');
      }
    });
    await tester.pumpAndSettle();

    expect(money.invoiceReminders[invoice.id], hasLength(1));
    expect(shared.single.mime, 'application/pdf');
    expect(shared.single.text, contains(invoice.number),
        reason: 'the share text names the invoice');
    expect(find.text('Reminder recorded.'), findsOneWidget);
    await openInvoice(tester, invoice.id);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('invoice-page-story')),
        matching: find.text('Reminder 1 sent'),
      ),
      findsOneWidget,
      reason: 'the page\'s story tells the recorded reminder',
    );
  });

  testWidgets(
      'MATCH with NO registered payment (0068): the dialog explains that '
      'the payment must be recorded first, offers that, and matches nothing',
      (tester) async {
    final money = await seededMoney(matched: false);
    final invoice = money.invoices.single;
    // The page offers the match of the payment it read.
    final payId = money.seedPayment('member-1', invoice.totalCents);
    await pumpInvoices(
      tester,
      money: money,
      events: registeredPayment('member-1', invoice.totalCents),
    );

    // Matched from the invoice page's bottom bar, opened from the home.
    await openInvoice(tester, invoice.id);
    // Meanwhile the payment is gone from the customer's account.
    money.ledger.removeWhere((e) => e.id == payId);
    await tester.tap(find.byKey(const ValueKey('invoice-page-match')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('invoice-match-no-payments')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('invoice-match-confirm')), findsNothing,
        reason: 'nothing to map — no button that could create a match');
    await tester.tap(find.byKey(const ValueKey('invoice-match-receive')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('invoice-payment-amount')),
        findsOneWidget, reason: 'the form that records it on the invoice');
    expect(money.invoiceMatchesStore, isEmpty,
        reason: 'nothing is booked before Save');
  });

  testWidgets(
      'E-INVOICE (0066, EU workspace): the sheet says WHERE the file has to '
      'go, then even a PLAIN member shares the EN 16931 XML', (tester) async {
    final shared = <({String name, String mime, Uint8List bytes})>[];
    final workspace = FakeWorkspaceRepository.withWorkspace();
    // 0069 — a workspace WITH its legal identity: without it the export
    // refuses (see the readiness test below).
    workspace.workspaces[0] = workspace.workspaces[0].copyWith(
      legalId: 'HRB 12345 B',
      city: 'Berlin',
      postalCode: '10115',
    );
    workspace.myMember =
        workspace.myMember.copyWith(isOwner: false, isAdmin: false);
    final money = await pumpInvoices(
      tester,
      money: await seededMoney(),
      workspace: workspace,
      sharer: ({required bytes, required fileName, required mimeType, text})
          async {
        shared.add((name: fileName, mime: mimeType, bytes: bytes));
              return FileShareOutcome.sent;
      },
    );
    final invoice = money.invoices.single;

    // The fake workspace is DE — EU, so the export exists for everyone.
    await openInvoice(tester, invoice.id);
    // Issuer-only actions stay hidden for the plain member.
    expect(find.byKey(const ValueKey('invoice-remind-action')), findsNothing);
    expect(find.byKey(const ValueKey('invoice-void-action')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('invoice-einvoice-action')));
    await tester.pumpAndSettle();

    // Germany imposes no channel — the sheet says so instead of leaving
    // "where do I send this?" to the reader.
    expect(find.textContaining('XRechnung'), findsOneWidget);
    expect(find.textContaining('OZG-RE'), findsOneWidget);
    expect(find.byKey(const ValueKey('invoice-einvoice-format-warning')),
        findsNothing, reason: 'EN 16931 UBL is fine on a German route');

    await tester.tap(find.byKey(const ValueKey('invoice-einvoice-share')));
    await tester.pumpAndSettle();

    expect(shared.single.name, 'inv-2026-0001.xml');
    expect(shared.single.mime, 'application/xml');
    final xml = String.fromCharCodes(shared.single.bytes);
    expect(xml, contains('urn:cen.eu:en16931:2017'));
    expect(xml, contains('INV-2026-0001'));
  });

  testWidgets(
      'outside the EU there is no e-invoice affordance — the sheet offers '
      'the PDF only', (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace();
    workspace.workspaces[0] =
        workspace.workspaces[0].copyWith(countryCode: 'CH');
    workspace.myMember =
        workspace.myMember.copyWith(isOwner: false, isAdmin: false);
    final money = await pumpInvoices(
      tester,
      money: await seededMoney(),
      workspace: workspace,
    );
    await openInvoice(tester, money.invoices.single.id);
    expect(find.byKey(const ValueKey('invoice-einvoice-action')),
        findsNothing);
    expect(
      find.byKey(ValueKey('invoice-share-${money.invoices.single.id}')),
      findsOneWidget,
    );
  });
  testWidgets(
      'THE MONTH: the To do opens the month\'s flow, which lists last '
      'month\'s uninvoiced members; Issue invoices the month and the member '
      'leaves the list', (tester) async {
    final money = DemoMoney();
    await pumpInvoices(tester, money: money);
    final prev = DateTime(kTestNow.year, kTestNow.month - 1);
    final prevPeriod =
        '${prev.year}-${prev.month.toString().padLeft(2, '0')}';

    // #3587 — the home's To do names the month to invoice; its entry
    // opens the month's flow (R1-e).
    await openTheMonth(tester);

    // Flo's previous month derives a total → listed, ticked.
    expect(find.byKey(const ValueKey('invoice-month-line-member-1')),
        findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('invoice-month-issue')));
    await tester.pumpAndSettle();

    expect(money.invoices.single.period, prevPeriod);
    expect(money.invoices.single.memberId, 'member-1');
    await tester.tap(find.byKey(const ValueKey('result-done')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('invoicing-todo-invoiceTheMonth')),
      findsNothing,
      reason: 'an invoiced month leaves the To do',
    );
  });

  testWidgets(
      'HUB sweep: Invoice all issues one invoice per listed member',
      (tester) async {
    final money = DemoMoney();
    final workspace = FakeWorkspaceRepository.withWorkspace()
      ..memberNames = {'member-1': 'Flo', 'member-2': 'Ana'};
    workspace.otherMembers.add(workspace.myMember.copyWith(
      id: 'member-2',
      userId: 'user-2',
      isOwner: false,
      isAdmin: false,
    ));
    await pumpInvoices(tester, money: money, workspace: workspace);

    await openTheMonth(tester);
    expect(find.byKey(const ValueKey('invoice-month-line-member-2')),
        findsOneWidget);

    // Every listed member is ticked; one Issue invoices them all.
    expect(money.invoices, isEmpty, reason: 'nothing issued before Issue');
    await tester.tap(find.byKey(const ValueKey('invoice-month-issue')));
    await tester.pumpAndSettle();

    expect(money.invoices, hasLength(2));
    expect(money.invoices.map((i) => i.memberId).toSet(),
        {'member-1', 'member-2'});
    expect(find.text('2 invoices issued'), findsOneWidget);
  });

  testWidgets(
      'PROFORMA (0072): the month\'s line shares the month as a proforma '
      'and issues NOTHING', (tester) async {
    final shared = <({String name, String mime})>[];
    final money = await pumpInvoices(
      tester,
      sharer: ({required bytes, required fileName, required mimeType, text})
          async {
        shared.add((name: fileName, mime: mimeType));
              return FileShareOutcome.sent;
      },
    );

    await openTheMonth(tester);
    await tester
        .tap(find.byKey(const ValueKey('invoice-month-proforma-member-1')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      // #514 — the triad sheet; Share hands the proforma out.
      await tester.tap(find.byKey(const ValueKey('proforma-share')));
      await tester.pump();
      // The chain reads providers BEFORE it renders: give the whole of it
      // real time, or the font load lands back on the fake clock.
      await untilReal(() => shared.isNotEmpty, what: 'the PDF share');
    });
    await tester.pumpAndSettle();

    expect(shared.single.mime, 'application/pdf');
    expect(shared.single.name, contains('proforma'),
        reason: 'the file must never look like the invoice');
    expect(money.invoices, isEmpty,
        reason: 'a proforma issues nothing — no number is burned');
  });

  testWidgets(
      'PROFORMA (0072): an issued invoice is re-sent as a payment request '
      'from its page (More)', (tester) async {
    final shared = <String>[];
    final money = await seededMoney(matched: false);
    await pumpInvoices(
      tester,
      money: money,
      sharer: ({required bytes, required fileName, required mimeType, text})
          async {
        shared.add(fileName);
        return FileShareOutcome.sent;
      },
    );
    final invoice = money.invoices.single;
    await openInvoice(tester, invoice.id);
    await invoicePageMore(tester, 'invoice-more-proforma');
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('proforma-share')));
      await tester.pump();
      await untilReal(() => shared.isNotEmpty, what: 'the PDF share');
    });
    await tester.pumpAndSettle();

    expect(shared.single, contains('proforma'));
    expect(money.invoices.single.isVoided, isFalse,
        reason: 're-sending changes nothing about the issued document');
  });

  testWidgets(
      'LIFECYCLE (0067): an issued invoice stays OPEN until matched; an '
      'exact match archives it with the Paid badge', (tester) async {
    final money = await seededMoney(matched: false);
    // #3587 R1-d — past its term, so the page leads with the reminder.
    money.invoices[0] = money.invoices[0].copyWith(
      issuedAt: kTestNow.subtract(const Duration(days: 20)),
      // #4051 the due date frozen at issue moves with it
      dueOn: money.invoices[0].dueOn?.subtract(const Duration(days: 20)),
    );
    final events = FakeEventRepository();
    final sharedTexts = <String?>[];
    await pumpInvoices(
      tester,
      money: money,
      events: events,
      sharer: ({required bytes, required fileName, required mimeType, text})
          async {
        sharedTexts.add(text);
              return FileShareOutcome.sent;
      },
    );
    final invoice = money.invoices.single;

    // #3587 — the home: the invoice is owed and on the open list;
    // remind and match from its sheet.
    expect(invoicingOwedFigures, findsOneWidget);
    final row = await invoicingRow(tester, invoice.id);
    expect(row, findsOneWidget);
    expect(find.byKey(const ValueKey('invoicing-filter-open')), findsOneWidget);

    // Reminders still work from here: the page's bottom bar.
    await openInvoice(tester, invoice.id);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('invoice-page-remind')));
      // #3742 — the reminder reads its rules and template first, then
      // builds, shares and records: let that real work finish.
      for (var i = 0; i < 200 && money.invoiceReminders[invoice.id] == null; i++) {
        await tester.pump();
        await Future<void>.delayed(Duration.zero);
      }
      if (money.invoiceReminders[invoice.id] == null) {
        fail('the reminder was not recorded');
      }
    });
    await tester.pumpAndSettle();
    expect(money.invoiceReminders[invoice.id], hasLength(1));
    expect(sharedTexts.single, contains(invoice.number));

    // The exact match closes it — 0068: mapped to the REGISTERED
    // payment, never a typed amount.
    final payId =
        money.seedPayment('member-1', invoice.totalCents, description: 'IBAN');
    events.events.addAll(
        registeredPayment('member-1', invoice.totalCents).events);
    // What the live change of the account reads again.
    final container = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
    invalidationFor('ledger_entries').providers.forEach(container.invalidate);
    await tester.pumpAndSettle();
    // The page now leads with "Match the payment".
    await openInvoice(tester, invoice.id);
    await tester.tap(find.byKey(const ValueKey('invoice-page-match')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('invoice-match-amount')), findsNothing,
        reason: 'no typed amount — the payment picker is the only input');
    await tester
        .tap(find.byKey(ValueKey('invoice-match-payment-$payId')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('invoice-match-confirm')));
    await tester.pumpAndSettle();

    // (The snack queues behind the reminder snack — the store is the
    // truth here.)
    expect(money.invoiceMatchesStore[invoice.id]!.resolution, 'exact');
    expect(money.invoiceMatchesStore[invoice.id]!.paymentLedgerId, payId,
        reason: 'the match records WHICH payment settled the invoice');
    await closeInvoicePage(tester);
    expect(row, findsNothing,
        reason: 'a matched invoice leaves the open invoices');
    await showPaidInvoices(tester);
    expect(row, findsOneWidget, reason: 'only matched invoices close');
    expect(find.descendant(of: row, matching: find.textContaining('Paid')),
        findsOneWidget);
  });

  testWidgets(
      'OVERPAYMENT (0067): the dialog offers forced-OK or a credit note '
      '— the credit note lands the excess on the ledger', (tester) async {
    final money = await seededMoney(matched: false);
    final payId = money.seedPayment('member-1', 20000);
    await pumpInvoices(
      tester,
      money: money,
      events: registeredPayment('member-1', 20000),
    );
    final invoice = money.invoices.single;

    // #3587 R1-d — matched from the invoice page's bottom bar, opened from
    // the home.
    await openInvoice(tester, invoice.id);
    await tester.tap(find.byKey(const ValueKey('invoice-page-match')));
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(ValueKey('invoice-match-payment-$payId')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('invoice-match-credit-note')),
        findsOneWidget);
    expect(
        find.byKey(const ValueKey('invoice-match-force')), findsOneWidget);
    // Credit note is preselected — confirm.
    await tester.tap(find.byKey(const ValueKey('invoice-match-confirm')));
    await tester.pumpAndSettle();

    final match = money.invoiceMatchesStore[invoice.id]!;
    expect(match.resolution, 'over_credit_note');
    expect(match.paidCents, 20000);
    final credit = money.ledger.last;
    expect(credit.kind, LedgerKind.credit);
    expect(credit.amountCents, 20000 - invoice.totalCents,
        reason: 'the excess becomes a ledger credit note');
    expect(credit.description, contains(invoice.number));
  });

  testWidgets(
      'UNDERPAYMENT (0067): accepting less REQUIRES a note — the inline '
      'error blocks an empty one', (tester) async {
    final money = await seededMoney(matched: false);
    final payId = money.seedPayment('member-1', 10000);
    await pumpInvoices(
      tester,
      money: money,
      events: registeredPayment('member-1', 10000),
    );
    final invoice = money.invoices.single;

    // #3587 R1-d — matched from the invoice page's bottom bar, opened from
    // the home.
    await openInvoice(tester, invoice.id);
    await tester.tap(find.byKey(const ValueKey('invoice-page-match')));
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(ValueKey('invoice-match-payment-$payId')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('invoice-match-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('A note is required.'), findsOneWidget);
    expect(money.invoiceMatchesStore, isEmpty);

    await tester.enterText(
      find.byKey(const ValueKey('invoice-match-note')),
      'Hardship agreed with Flo',
    );
    await tester.tap(find.byKey(const ValueKey('invoice-match-confirm')));
    await tester.pumpAndSettle();
    final match = money.invoiceMatchesStore[invoice.id]!;
    expect(match.resolution, 'under_accepted');
    expect(match.note, 'Hardship agreed with Flo');
  });

  testWidgets(
      'VALIDATION (0067): with a rule configured the match awaits the '
      'quorum — the card shows the chip and no further actions',
      (tester) async {
    final money = await seededMoney(matched: false)
      ..matchPolicyConfigured = true;
    final invoice = money.invoices.single;
    final payId = money.seedPayment('member-1', invoice.totalCents);
    await pumpInvoices(
      tester,
      money: money,
      events: registeredPayment('member-1', invoice.totalCents),
    );

    // #3587 R1-d — matched from the invoice page's bottom bar, opened from
    // the home.
    await openInvoice(tester, invoice.id);
    await tester.tap(find.byKey(const ValueKey('invoice-page-match')));
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(ValueKey('invoice-match-payment-$payId')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('invoice-match-confirm')));
    await tester.pumpAndSettle();

    expect(money.invoiceMatchesStore[invoice.id]!.pending, isTrue);
    // #3587 — the pending match stays open, counted To confirm, and its
    // page offers no further match or reminder. #3607 — the invoice is a
    // page over the home: closed first.
    await closeInvoicePage(tester);
    expect(
      owedBucketShown(tester, 'toConfirm'),
      isTrue,
      reason: 'the pending match awaits validation',
    );
    await openInvoice(tester, invoice.id);
    expect(find.text('Waits for a second approval'), findsWidgets);
    expect(find.byKey(const ValueKey('invoice-page-match')), findsNothing);
    expect(find.byKey(const ValueKey('invoice-page-remind')), findsNothing);
  });

  testWidgets(
      'ONE ACTIVE INVOICE PER MONTH (0067): issuing the same month again '
      'refuses with the pinned message', (tester) async {
    final money = await seededMoney(matched: false);
    await pumpInvoices(tester, money: money);

    await tester.tap(find.byKey(const ValueKey('invoicing-new')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('invoice-member-dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Flo').last);
    await tester.pumpAndSettle();
    // The seed covers the RUNNING month.
    await tester.tap(find.byKey(const ValueKey('invoice-period-next')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('invoice-submit')));
    await tester.pumpAndSettle();

    expect(
      find.text('This month is already invoiced for this member.'),
      findsOneWidget,
    );
    expect(money.invoices, hasLength(1));
  });

  testWidgets(
      'INVOICE PAGE: a row opens the invoice IN THE APP — its positions, '
      'its total, its status and the payment that closed it',
      (tester) async {
    final money = await pumpInvoices(tester, money: await seededMoney());
    final invoice = money.invoices.single;

    // #3587 R1-d — the invoice page.
    await openInvoice(tester, invoice.id);

    expect(find.text('Invoice ${invoice.number}'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('invoice-page-lines')),
        matching: find.textContaining(RegExp(r'^Subscription \w+ 50%$')),
      ),
      findsOneWidget,
      reason: 'reading an invoice no longer requires downloading a PDF',
    );
    final summary = find.byKey(const ValueKey('invoice-page-summary'));
    expect(find.descendant(of: summary, matching: find.text('€166.00')),
        findsOneWidget);
    expect(find.descendant(of: summary, matching: find.text('Paid in full')),
        findsOneWidget);
    expect(
      find.descendant(of: summary, matching: find.textContaining(RegExp(r'^Paid \w+ \d+$'))),
      findsOneWidget,
      reason: 'the status chip says it is paid, and when',
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('invoice-page-story')),
        matching: find.text('Paid'),
      ),
      findsOneWidget,
      reason: 'the match that closed it (0067), in the story',
    );
    // Immutability holds: nothing here edits or deletes.
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets(
      'FILTERED EMPTY: filters that match nothing say so — and Clear '
      'filters brings the archive back', (tester) async {
    final money = DemoMoney();
    await money.invoiceCommands.createInvoice(
        workspaceId: 'ws-1', memberId: 'member-1', period: '2026-06');
    await money.invoiceCommands.createInvoice(
        workspaceId: 'ws-1', memberId: 'member-2', period: '2026-07');
    for (final invoice in List.of(money.invoices)) {
      await money.invoiceCommands.matchInvoice(
        invoiceId: invoice.id,
        paymentLedgerId:
            money.seedPayment(invoice.memberId, invoice.totalCents),
        resolution: MatchResolution.exact,
      );
    }
    await pumpInvoices(tester, money: money, workspace: _reader());

    // Ana has nothing in June.
    await tester.tap(find.byKey(const ValueKey('invoice-filter-member')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ana').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('invoice-filter-period')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('June 2026').last);
    await tester.pumpAndSettle();

    expect(find.text('No invoice matches these filters.'), findsOneWidget,
        reason: 'a filtered-empty list is not an empty archive');
    expect(find.text('No invoices yet.'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('invoice-filter-clear')));
    await tester.pumpAndSettle();
    expect(find.byType(ListTile), findsNWidgets(2));
  });

  testWidgets(
      "MEMBER VIEW (0072): erroneous invoices are hidden, a partial "
      'payment reads as such, and the PDF they render is stamped a COPY',
      (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace();
    workspace.myMember =
        workspace.myMember.copyWith(isOwner: false, isAdmin: false);
    final money = DemoMoney();
    // One partially paid, one tagged erroneous.
    final partial = await money.invoiceCommands.createInvoice(
        workspaceId: 'ws-1', memberId: 'member-1', period: '2026-05');
    await money.invoiceCommands.matchInvoice(
      invoiceId: partial,
      paymentLedgerId: money.seedPayment('member-1', 5000),
      resolution: MatchResolution.underAccepted,
      note: 'Rest next month',
    );
    final wrong = await money.invoiceCommands.createInvoice(
        workspaceId: 'ws-1', memberId: 'member-1', period: '2026-06');
    await money.invoiceCommands.voidInvoice(wrong);

    final shared = <Uint8List>[];
    await pumpInvoices(
      tester,
      money: money,
      workspace: workspace,
      sharer: ({required bytes, required fileName, required mimeType, text})
          async {
        shared.add(bytes);
              return FileShareOutcome.sent;
      },
    );

    expect(find.byKey(ValueKey('invoice-$wrong')), findsNothing,
        reason: 'a cancelled invoice owes the member nothing');
    expect(find.byKey(ValueKey('invoice-$partial')), findsOneWidget);
    expect(find.text('Partially paid'), findsOneWidget);

    await openInvoice(tester, partial);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(ValueKey('invoice-share-$partial')));
      await tester.pump();
      await untilReal(() => shared.isNotEmpty, what: 'the PDF share');
    });
    await tester.pumpAndSettle();

    expect(String.fromCharCodes(shared.single.take(5)), '%PDF-');
    expect(_isWatermarked(shared.single), isTrue,
        reason: 'the member holds a COPY — the issuer keeps the original');
  });

  testWidgets(
      'a NARROW phone renders the archive row without overflowing — number, '
      'status, month, amount and the download button', (tester) async {
    final money = DemoMoney();
    await money.invoiceCommands.createInvoice(
        workspaceId: 'ws-1', memberId: 'member-1', period: '2026-06');
    await money.invoiceCommands.matchInvoice(
      invoiceId: money.invoices.single.id,
      paymentLedgerId:
          money.seedPayment('member-1', money.invoices.single.totalCents),
      resolution: MatchResolution.exact,
    );
    // #3587 — the archive row is the reader's (an issuer has the home).
    await pumpInvoices(tester, money: money, workspace: _reader());
    // Shrink AFTER the pump — pumpInvoices sizes the view for the hub.
    tester.view.physicalSize = const Size(360, 780);
    await tester.pumpAndSettle();

    final invoice = money.invoices.single;
    expect(find.byKey(ValueKey('invoice-${invoice.id}')), findsOneWidget);
    expect(find.text(invoice.number), findsOneWidget,
        reason: 'the number never ellipsizes (0068 field report)');
    expect(
      find.byKey(ValueKey('invoice-download-row-${invoice.id}')),
      findsOneWidget,
    );
    // A RenderFlex overflow would have been thrown by now.
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'E-INVOICE READINESS (0069): without a legal identity the export '
      'REFUSES and names what EN 16931 is missing; the owner is offered '
      'the fix', (tester) async {
    final money = await pumpInvoices(tester, money: await seededMoney());

    // #3587 R1-d — the invoice page's More → E-invoice.
    await openInvoice(tester, money.invoices.single.id);
    await invoicePageMore(tester, 'invoice-more-einvoice');

    expect(find.byKey(const ValueKey('invoice-einvoice-blocked')),
        findsOneWidget);
    expect(find.textContaining('company registration number'),
        findsOneWidget,
        reason: 'BR-CO-26 in the owner\'s words, not as a rule code');
    expect(find.byKey(const ValueKey('invoice-einvoice-download')),
        findsNothing,
        reason: 'handing out a file every validator rejects helps nobody');
    expect(find.byKey(const ValueKey('invoice-einvoice-fix-identity')),
        findsOneWidget);
  });

  testWidgets(
      'E-INVOICE ROUTING: where the domestic mandate runs on a national '
      'syntax the sheet warns instead of looking compliant (IT → SdI)',
      (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace();
    workspace.workspaces[0] =
        workspace.workspaces[0].copyWith(countryCode: 'IT');
    final money = await pumpInvoices(
      tester,
      money: await seededMoney(),
      workspace: workspace,
    );

    // #3587 R1-d — the invoice page's More → E-invoice.
    await openInvoice(tester, money.invoices.single.id);
    await invoicePageMore(tester, 'invoice-more-einvoice');

    expect(find.textContaining('SdI'), findsWidgets);
    expect(find.byKey(const ValueKey('invoice-einvoice-format-warning')),
        findsOneWidget,
        reason: 'SdI takes FatturaPA — this EN 16931 file is not it');
  });
}
