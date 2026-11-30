// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4165 (1042) -- an account holding a billing access declares the open standalone invoices of its subject paid from
// the subject's card in Me › Finances, without being a member: the commands enter the business through the billed
// entry (no membership read) and act for the subject; a selection never mixes billed and member invoices. On a phone
// (390) and at a desk (1440): the declaration after one confirmation, a refusal in its own words with nothing
// recorded, and a lost answer that is declared again.
import 'package:deskilo/core/backend/operation_context.dart' show WorkspaceTarget;
import 'package:deskilo/core/demo/data/account_activity_repository.dart';
import 'package:deskilo/core/demo/data/money/demo_member_account_commands.dart';
import 'package:deskilo/core/demo/data/money_repository.dart';
import 'package:deskilo/features/money/application/finance_selection_commands.dart';
import 'package:deskilo/features/money/domain/finance_overview.dart';
import 'package:deskilo/features/money/domain/finance_selection.dart';
import 'package:deskilo/features/money/domain/payment_claims.dart';
import 'package:deskilo/features/money/presentation/screens/my_finances_screen.dart';
import 'package:deskilo/features/money/providers/finance_selection_provider.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
const _subject = 'subject-lindner-111111';

const _sizes = <String, Size>{
  'phone 390': Size(390, 844),
  'desk 1440': Size(1440, 900),
};

FinanceInvoice _row(String id, int total, {String subject = _subject, bool billed = true, bool payable = true}) => FinanceInvoice(
  id: id,
  workspaceId: 'ws-1',
  workspaceName: 'Kessler Conseil',
  installationId: 'inst-1',
  number: 'K-$id',
  issuedAt: DateTime.utc(2026, 11),
  dueOn: DateTime.utc(2026, 12, 20),
  totalCents: total,
  paidCents: 0,
  currency: 'EUR',
  state: FinanceState.open,
  stillDueCents: total,
  payable: payable,
  timezone: 'Europe/Paris',
  financialSubjectId: subject,
  billingOnly: billed,
);

/// The Demo's commands, recording each declaration; [refuse] refuses as the server would, [lose] loses the first
/// answer (a network failure after sending).
class _Recording extends DemoMemberAccountCommands {
  // ignore: use_super_parameters -- the Demo's parameter is private (`_m`): a super parameter cannot name it
  _Recording(FakeMoneyRepository money, {this.refuse, this.lose = false}) : super(money);
  final ClaimRefusal? refuse;
  bool lose;
  final declared = <({String memberId, InvoiceClaim claim})>[];

  @override
  Future<String> declareInvoicesPaid({required String workspaceId, required String memberId, required InvoiceClaim claim}) async {
    if (refuse case final r?) throw ClaimRefused(r);
    if (lose) {
      lose = false;
      throw Exception('the answer was lost');
    }
    declared.add((memberId: memberId, claim: claim));
    return 'evt-${declared.length}';
  }
}

FinanceCommandTarget _target(WorkspaceTarget target, String subject, _Recording commands) => FinanceCommandTarget(
  target: target, memberId: subject, currency: 'EUR', businessName: 'Kessler Conseil',
  commands: commands, gateway: FakeMoneyRepository().paymentGateway,
  isCurrent: () => true, release: () {}, open: () async => false);

void main() {
  group('the commands', () {
    test('a billed selection enters through the billed entry and acts for its subject', () async {
      final money = FakeMoneyRepository();
      final commands = _Recording(money);
      final entered = <String>[];
      final selection = FinanceSelection([_row('a', 12000), _row('b', 3000)]);
      final c = FinanceSelectionCommands(
        enter: (_) async => fail('a billed selection never enters as a member'),
        enterBilled: (target, {required subjectId, required businessName, required currency}) async {
          entered.add('$subjectId $businessName $currency');
          return _target(target, subjectId, commands);
        },
      );
      expect(await c.declare(selection), isTrue);
      expect(entered, ['$_subject Kessler Conseil EUR']);
      expect(commands.declared.single.memberId, _subject);
      expect(commands.declared.single.claim.standalone, isTrue);
      expect(commands.declared.single.claim.amountCents, 15000);
      expect(commands.declared.single.claim.invoiceIds, unorderedEquals(['a', 'b']));
    });

    test('without a billed entry, or with a member invoice mixed in, nothing is sent', () async {
      final commands = _Recording(FakeMoneyRepository());
      final none = FinanceSelectionCommands(enter: (_) async => null);
      expect(await none.declare(FinanceSelection([_row('a', 12000)])), isFalse);
      final mixed = FinanceSelectionCommands(
        enter: (_) async => null,
        enterBilled: (target, {required subjectId, required businessName, required currency}) async =>
            _target(target, subjectId, commands),
      );
      expect(await mixed.declare(FinanceSelection([_row('a', 12000), _row('m', 500, billed: false)])), isFalse);
      expect(commands.declared, isEmpty);
    });
  });

  for (final MapEntry(key: label, value: size) in _sizes.entries) {
    group('the card, $label', () {
      Future<_Recording> pump(WidgetTester tester, {ClaimRefusal? refuse, bool lose = false, List<FinanceInvoice>? billed}) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final commands = _Recording(FakeMoneyRepository(), refuse: refuse, lose: lose);
        await pumpApp(
          tester,
          const MyFinancesScreen(),
          overrides: [
            ...standardTestOverrides(
              accountActivity: FakeAccountActivityRepository()
                ..financeOverview = FinanceOverview(billed: billed ?? [_row('a', 12000), _row('b', 3000)]),
            ),
            financeBilledEntryProvider.overrideWithValue(
              (target, {required subjectId, required businessName, required currency}) async =>
                  _target(target, subjectId, commands),
            ),
          ],
        );
        await tester.pumpAndSettle();
        return commands;
      }

      Future<void> declare(WidgetTester tester) async {
        final button = find.byKey(const ValueKey('billed-declare-inst-1:ws-1-$_subject'));
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('finances-confirm-send')));
        await tester.pumpAndSettle();
      }

      testWidgets('the open invoices are declared for the subject after one confirmation', (tester) async {
        final commands = await pump(tester);
        await declare(tester);
        expect(commands.declared.single.memberId, _subject);
        expect(commands.declared.single.claim.amountCents, 15000);
        expect(find.text(_en.financesDeclaredSent('Kessler Conseil')), findsOneWidget);
      });

      testWidgets('a refusal is said in its own words and nothing is recorded', (tester) async {
        final commands = await pump(tester, refuse: ClaimRefusal.notYours);
        await declare(tester);
        expect(commands.declared, isEmpty);
        expect(find.text(_en.claimRefusedNotYours), findsOneWidget);
      });

      testWidgets('a lost answer is told, and the declaration is made again', (tester) async {
        final commands = await pump(tester, lose: true);
        await declare(tester);
        expect(commands.declared, isEmpty);
        expect(find.text(_en.financesDeclareFailed), findsOneWidget);
        await declare(tester);
        expect(commands.declared.single.memberId, _subject);
      });

      testWidgets('nothing to declare: no button', (tester) async {
        await pump(tester, billed: [_row('a', 12000, payable: false)]);
        expect(find.byKey(const ValueKey('billed-declare-inst-1:ws-1-$_subject')), findsNothing);
      });
    });
  }
}
