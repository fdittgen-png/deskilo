// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The bank statement import end to end over the in-memory store that keeps
// the server's rules (#2380): the camt.054 fixture's QR and RF payments
// are confirmed against their two invoices in one press and the third
// movement stays in the work list; the same file again imports nothing;
// two movements alike in every field but their bank ids stay two; an
// overlapping spreadsheet without bank ids waits for a review instead of
// collapsing; a refused file sends nothing; a decision the store refuses
// leaves the movement as it was.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/application/bank_import_commands.dart';
import 'package:deskilo/features/money/domain/bank/bank_import_settings.dart';
import 'package:deskilo/features/money/domain/bank/bank_match.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/domain/bank/csv_statement.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

const _settings = BankImportSettings();

Invoice _invoice(String number, int total, {String member = 'm1'}) => Invoice(
  id: 'id-$number',
  workspaceId: 'ws-1',
  memberId: member,
  number: number,
  issuedAt: DateTime.utc(2026, 10, 2),
  title: number,
  lines: const [],
  totalCents: total,
  currency: 'CHF',
  memberName: 'Demo Member',
  memberAddress: '',
  workspaceName: 'Space',
  workspaceAddress: '',
  issuerName: 'Space',
  signature: '',
);

List<int> _fixture(String name) =>
    File('test/features/money/fixtures/bank/$name').readAsBytesSync();

void main() {
  late DemoMoney money;
  late FakeBankStatementRepository bank;
  late BankImportCommands commands;

  setUp(() {
    money = DemoMoney();
    // The fixture's QR reference 210000000003139471430009017 and RF
    // reference RF18539007547034 are these numbers' own references.
    money.invoices.addAll([
      _invoice('21000000000313947143000901', 12000),
      _invoice('539007547034', 8050, member: 'm2'),
    ]);
    bank = FakeBankStatementRepository(money: money, today: DateTime.utc(2026, 10, 26));
    commands = BankImportCommands(bank);
  });

  Future<BankImportOutcome> import(List<int> bytes, BankFileFormat format, {BankCsvMapping? csv}) =>
      commands.importFile(
        'ws-1',
        bytes: bytes,
        fileName: 'f',
        format: format,
        settings: _settings,
        into: (bankAccountId: null, csv: csv, qif: null),
      );

  test('camt.054: the QR and the RF payment settle their two invoices in one '
      'press, the third stays in the work list, the same file again adds '
      'nothing', () async {
    final first = await import(_fixture('camt054_notification.xml'), BankFileFormat.camt054);
    expect(first.refused, isNull);
    expect(first.result!.created, 3);
    final id = first.result!.statementId;
    var lines = await bank.fetchLines(id);
    final open = openInvoices(money.invoices, money.invoiceMatchesStore);
    expect(
      (await commands.confirmSureMatches(
        BankWorkList(lines, open, windowDays: 60).sureBatch,
      )).map((l) => l.status),
      [BankLineStatus.matched, BankLineStatus.matched],
    );
    lines = await bank.fetchLines(id);
    expect(
      lines.where((l) => l.status == BankLineStatus.matched).map((l) => l.invoiceNumber),
      unorderedEquals(['21000000000313947143000901', '539007547034']),
    );
    final rest = lines.where((l) => l.status.isOpen).single;
    expect(rest.amountCents, 3000);
    expect(money.invoiceMatchesStore.keys, unorderedEquals(['id-21000000000313947143000901', 'id-539007547034']));
    expect(
      money.ledger.where((e) => e.amountCents == 12000 || e.amountCents == 8050),
      hasLength(2),
      reason: 'one payment credit per movement, no more',
    );

    final again = await import(_fixture('camt054_notification.xml'), BankFileFormat.camt054);
    expect(again.result!.repeated, isTrue);
    expect(again.result!.statementId, id);
    expect(await bank.fetchStatements('ws-1'), hasLength(1));
    expect(
      await commands.confirmSureMatches(
        BankWorkList(
          await bank.fetchLines(id),
          openInvoices(money.invoices, money.invoiceMatchesStore),
          windowDays: 60,
        ).sureBatch,
      ),
      isEmpty,
      reason: 'a settled movement is not confirmed twice',
    );
  });

  test('two movements alike but for their bank ids are two; a later file '
      'repeating one by its bank id adds only the other', () async {
    String file(List<String> ids) => [
      'date;amount;ref;id',
      for (final id in ids) '2026-10-20;120.00;RF18539007547034;$id',
    ].join('\n');
    const mapping = BankCsvMapping(
      account: 'CH9300762011623852957',
      delimiter: ';',
      fixedCurrency: 'CHF',
      bookingDate: 0,
      amount: 1,
      reference: 2,
      transactionId: 3,
    );
    final one = await import(utf8.encode(file(['A', 'B'])), BankFileFormat.csv, csv: mapping);
    expect(one.result!.created, 2);
    final two = await import(utf8.encode(file(['B', 'C'])), BankFileFormat.csv, csv: mapping);
    expect((two.result!.created, two.result!.known, two.result!.review), (1, 1, 0));
  });

  test('an overlapping spreadsheet without bank ids waits for a review, and '
      'the review decides', () async {
    const mapping = BankCsvMapping(
      account: 'CH9300762011623852957',
      delimiter: ';',
      fixedCurrency: 'CHF',
      bookingDate: 0,
      amount: 1,
      remittance: 2,
    );
    final march = utf8.encode('date;amount;text\n2026-10-20;45.00;Coffee\n');
    final april = utf8.encode('date;amount;text\n2026-10-20;45.00;Coffee\n2026-10-21;12.00;Tea\n');
    expect((await import(march, BankFileFormat.csv, csv: mapping)).result!.created, 1);
    final second = (await import(april, BankFileFormat.csv, csv: mapping)).result!;
    expect((second.created, second.review), (1, 1));
    final review = (await bank.fetchLines(second.statementId))
        .singleWhere((l) => l.status == BankLineStatus.review);
    await expectLater(
      commands.confirm(review, invoiceId: 'id-539007547034', dueCents: 8050),
      throwsStateError,
      reason: 'a movement waiting for its review settles nothing',
    );
    expect(
      await commands.review(review, duplicate: true),
      BankLineStatus.duplicate,
    );
  });

  test('two movements carrying one invoice\'s QR reference: neither is sure, '
      'each waits for its own decision', () async {
    const mapping = BankCsvMapping(
      account: 'CH9300762011623852957',
      delimiter: ';',
      fixedCurrency: 'CHF',
      bookingDate: 0,
      amount: 1,
      reference: 2,
      transactionId: 3,
    );
    final file = utf8.encode(
      'date;amount;ref;id\n'
      '2026-10-20;120.00;210000000003139471430009017;Q1\n'
      '2026-10-21;120.00;210000000003139471430009017;Q2\n',
    );
    final id = (await import(file, BankFileFormat.csv, csv: mapping)).result!.statementId;
    final list = BankWorkList(
      await bank.fetchLines(id),
      openInvoices(money.invoices, money.invoiceMatchesStore),
      windowDays: 60,
    );
    expect(list.items.every((i) => i.suggestions.single.basis == BankMatchBasis.qrReference), isTrue);
    expect(list.sureBatch, isEmpty);
  });

  test('a lost answer: the match sent again keeps its request id, and each match has its own', () async {
    final lossy = _LossyBank(money: money, today: DateTime.utc(2026, 10, 26));
    commands = BankImportCommands(lossy);
    final id = (await import(_fixture('camt054_notification.xml'), BankFileFormat.camt054)).result!.statementId;
    final open = openInvoices(money.invoices, money.invoiceMatchesStore);
    final batch = BankWorkList(await lossy.fetchLines(id), open, windowDays: 60).sureBatch;
    final first = await commands.confirmSureMatches(batch);
    expect([for (final l in first) l.error == null], [false, true]);
    await commands.confirmSureMatches([first.first.item]);
    expect(lossy.sent, hasLength(3));
    expect(lossy.sent.first, lossy.sent.last);
    expect(lossy.sent.toSet(), hasLength(2));
    expect(money.ledger.where((e) => e.amountCents == 12000 || e.amountCents == 8050), hasLength(2));
  });

  test('a spreadsheet row worth nothing is refused, by its line', () async {
    const mapping = BankCsvMapping(
      account: 'A-1',
      delimiter: ';',
      fixedCurrency: 'CHF',
      bookingDate: 0,
      credit: 1,
      debit: 2,
    );
    final out = await import(
      utf8.encode('date;in;out\n2026-10-20;12.00;\n2026-10-21;;\n'),
      BankFileFormat.csv,
      csv: mapping,
    );
    expect(out.refused?.problem, BankFileProblem.badAmount);
    expect(out.refused?.line, 3);
    expect(await bank.fetchStatements('ws-1'), isEmpty);
  });

  test('a mapping names its problems: an account too long, a column chosen '
      'twice, and no currency needed when a column carries it', () {
    expect(
      bankCsvMappingProblems(
        account: 'x' * (BankColumnWidths.account + 1),
        currency: 'CHF',
        dateColumn: 0,
        amountColumn: 1,
      ),
      {BankCsvMappingProblem.account},
    );
    expect(
      bankCsvMappingProblems(
        account: 'A-1',
        currency: 'CHF',
        dateColumn: 0,
        amountColumn: 1,
        otherColumns: [1],
      ),
      {BankCsvMappingProblem.duplicateColumn},
    );
    expect(
      bankCsvMappingProblems(
        account: 'A-1',
        currency: '',
        dateColumn: 0,
        amountColumn: 1,
        currencyColumn: 2,
      ),
      isEmpty,
    );
  });

  test('an account or a bank id longer than its column refuses the file; '
      'an IBAN cell that is not one is left out', () async {
    BankCsvMapping mapping(String account) => BankCsvMapping(
      account: account,
      delimiter: ';',
      fixedCurrency: 'CHF',
      bookingDate: 0,
      amount: 1,
      counterpartyIban: 2,
      transactionId: 3,
    );
    final ok = utf8.encode('d;a;iban;id\n2026-10-20;5.00;n/a;T-1\n');
    final long = utf8.encode('d;a;iban;id\n2026-10-20;5.00;;${'T' * 141}\n');
    expect(
      (await import(ok, BankFileFormat.csv, csv: mapping('x' * 65))).refused?.problem,
      BankFileProblem.tooLong,
    );
    expect(
      (await import(long, BankFileFormat.csv, csv: mapping('A-1'))).refused?.problem,
      BankFileProblem.tooLong,
    );
    final kept = await import(ok, BankFileFormat.csv, csv: mapping('A-1'));
    expect(
      (await bank.fetchLines(kept.result!.statementId)).single.counterpartyIban,
      '',
    );
  });

  test('a refused file names its reason and sends nothing', () async {
    final out = await commands.importFile(
      'ws-1',
      bytes: _fixture('camt054_notification.xml'),
      fileName: 'f',
      format: BankFileFormat.camt054,
      settings: const BankImportSettings(maxLines: 2),
    );
    expect(out.refused?.problem, BankFileProblem.tooManyLines);
    expect(await bank.fetchStatements('ws-1'), isEmpty);
  });

  test('an under-payment resolves as accepted with its note', () async {
    final id = (await import(_fixture('camt054_notification.xml'), BankFileFormat.camt054)).result!.statementId;
    final lines = await bank.fetchLines(id);
    final thirty = lines.singleWhere((l) => l.amountCents == 3000);
    expect(
      await commands.confirm(
        thirty,
        invoiceId: 'id-539007547034',
        dueCents: 8050,
        note: 'paid in part',
      ),
      BankLineStatus.matched,
    );
    expect(money.invoiceMatchesStore['id-539007547034']!.resolution, 'under_accepted');
  });

  test('#2380 — the original is kept with the statement it produced, '
      'and read back byte for byte', () async {
    final bytes = _fixture('camt054_notification.xml');
    final outcome = await import(bytes, BankFileFormat.camt054);
    expect(outcome.result, isNotNull);
    final stored = (await bank.fetchStatements('ws-1')).single;
    expect(stored.sourceSha256, hasLength(64));
    expect(await bank.fetchOriginal('ws-1', stored.sourceSha256), bytes);
    // The same file again keeps one original.
    await import(bytes, BankFileFormat.camt054);
    expect(bank.originals, hasLength(1));
  });

  test('#2380 — an original the first import could not keep is kept by the '
      'next import of the same file', () async {
    final flaky = _NoOriginals(money: money, today: DateTime.utc(2026, 10, 26));
    final commands = BankImportCommands(flaky);
    final bytes = _fixture('camt054_notification.xml');
    Future<BankImportOutcome> once() => commands.importFile(
      'ws-1',
      bytes: bytes,
      fileName: 'f',
      format: BankFileFormat.camt054,
      settings: _settings,
    );
    // #5136 -- the statement is imported: the outcome says so, and that its file was not kept
    final first = await once();
    expect(first.result!.repeated, isFalse);
    expect(first.originalLost, isTrue);
    expect(await flaky.fetchStatements('ws-1'), hasLength(1));
    expect(flaky.originals, isEmpty);
    flaky.failing = false;
    final second = await once();
    expect(second.result!.repeated, isTrue);
    expect(second.originalLost, isFalse);
    expect(flaky.originals, hasLength(1));
  });

  test('#2380 — undoing a reconciliation sends nothing without a reason or '
      'for a movement that reconciles nothing; the same request id undoes '
      'once', () async {
    final bank = FakeBankStatementRepository(
      money: DemoMoney(),
      today: DateTime.utc(2026, 10, 26),
    );
    final commands = BankImportCommands(bank);
    bank.reportedPayments.add((
      payment: OutgoingCandidate(
        id: 'out-1',
        amountCents: 900,
        paidOn: DateTime.utc(2026, 10, 19),
        reference: '',
        payee: 'Studio Lumen',
      ),
      currency: 'CHF',
    ));
    final result = await bank.importStatement(
      'ws-1',
      statement: BankStatement(
        format: BankFileFormat.camt054,
        account: 'CH9300762011623852957',
        currency: 'CHF',
        lines: [
          BankLine(
            position: 1,
            bookingDate: DateTime.utc(2026, 10, 20),
            valueDate: DateTime.utc(2026, 10, 20),
            amountCents: -900,
            currency: 'CHF',
            transactionId: 'U1',
          ),
        ],
      ),
      sourceSha256: 'f' * 64,
      fileName: 'u.xml',
    );
    Future<StoredBankLine> current() async =>
        (await bank.fetchLines(result.statementId)).single;
    final open = await current();
    expect(
      await commands.unreconcileOut(open, reason: 'x', requestId: 'r0'),
      isNull,
      reason: 'an open movement reconciles nothing to undo',
    );
    await commands.reconcileOut(open, outgoingPaymentId: 'out-1');
    final reconciled = await current();
    expect(
      await commands.unreconcileOut(reconciled, reason: '  ', requestId: 'r1'),
      isNull,
    );
    expect(bank.unreconciliations, isEmpty);

    final long = 'w' * (BankColumnWidths.unreconcileReason + 20);
    expect(
      await commands.unreconcileOut(reconciled, reason: long, requestId: 'r1'),
      BankLineStatus.open,
    );
    expect(
      bank.unreconciliations['r1']!.reason.length,
      BankColumnWidths.unreconcileReason,
      reason: 'a reason longer than its column is cut to it',
    );
    expect(
      await commands.unreconcileOut(reconciled, reason: long, requestId: 'r1'),
      BankLineStatus.open,
      reason: 'the same request answers the same',
    );
    expect(bank.unreconciliations, hasLength(1));
    expect(bank.reportedPayments.map((r) => r.payment.id), ['out-1']);
  });
}

class _NoOriginals extends FakeBankStatementRepository {
  _NoOriginals({required super.money, required super.today});

  bool failing = true;

  @override
  Future<void> storeOriginal(
    String workspaceId, {
    required String sourceSha256,
    required List<int> bytes,
  }) {
    if (failing) throw StateError('storage unavailable (test)');
    return super.storeOriginal(
      workspaceId,
      sourceSha256: sourceSha256,
      bytes: bytes,
    );
  }
}

/// A bank that books, but loses its first answer on the way.
class _LossyBank extends FakeBankStatementRepository {
  _LossyBank({required super.money, required super.today});

  /// The request ids it was sent, in their order.
  final sent = <String>[];

  @override
  Future<BankLineStatus?> allocateLine(
    String lineId, {
    required List<BankSplitPart> parts,
    required String note,
    required String requestId,
  }) async {
    sent.add(requestId);
    final status = await super.allocateLine(lineId, parts: parts, note: note, requestId: requestId);
    if (sent.length == 1) throw StateError('the answer was lost');
    return status;
  }
}
