// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The month form invoices somebody who left for the months they were there in. Opened for any other month of theirs, or
// refused by the server because they left meanwhile, it says so and names the invoice that is the way for them; any other
// refusal keeps its own words. Here nothing is owed for a month they were there in.
import 'dart:async';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/money/domain/command_receipt.dart';
import 'package:deskilo/features/money/presentation/widgets/invoice_form_sheet.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/invoices.dart' show seededMoney;

const _left =
    'This person is no longer a member. A month is invoiced here only up to the last one they were a member in: '
    'for anything after that, write them an invoice for goods or services.';
const _general = 'Something went wrong. Please try again.';

final _line = find.byKey(const ValueKey('invoice-month-left-member'));
final _submit = find.byKey(const ValueKey('invoice-submit'));

/// The people of the business as the server knows them: Anna, who can leave, and Mia.
class _People {
  MemberStatus anna = MemberStatus.active;

  /// Whether the next read of them fails.
  bool unread = false;

  List<Member> get all {
    if (unread) throw StateError('the members cannot be read');
    return [_member('member-1', anna), _member('m-mia', MemberStatus.active)];
  }

  static Member _member(String id, MemberStatus status) =>
      Member(id: id, workspaceId: 'ws-1', userId: 'user-$id', isAdmin: false, isOwner: false, status: status, subscriptionPct: 50);
}

/// A server that refuses to issue: the subject is not one it invoices a month of. [meanwhile] happens before it answers.
class _Refusing extends DemoMoney {
  _Refusing(this.meanwhile);

  final VoidCallback meanwhile;

  @override
  DemoInvoiceCommands get invoiceCommands => _commands;
  late final _commands = _RefusingCommands(this);
}

/// The commands of [_Refusing].
class _RefusingCommands extends DemoInvoiceCommands {
  _RefusingCommands(this._o) : super(_o);
  final _Refusing _o;

  @override
  Future<String> issueInvoiceWithReceipt(InvoiceIssueCommand command) async {
    _o.meanwhile();
    throw const PostgrestException(message: 'unknown subject member', code: DkCode.dkn04);
  }
}

/// Opens the month form over [people], for [memberId] or in place of [replaces].
Future<void> _open(
  WidgetTester tester,
  _People people,
  DemoMoney money, {
  String? memberId,
  Invoice? replaces,
  Size size = const Size(900, 1400),
}) async {
  await pumpApp(
    tester,
    Scaffold(
      body: Consumer(
        builder: (context, ref, _) {
          ref
            ..watch(currentWorkspaceProvider)
            ..watch(workspaceMembersProvider);
          return TextButton(
            onPressed: () => unawaited(showInvoiceIssueSheet(context, ref, memberId: memberId, replaces: replaces)),
            child: const Text('open'),
          );
        },
      ),
    ),
    size: size,
    overrides: [
      ...standardTestOverrides(money: money, workspace: FakeWorkspaceRepository.withWorkspace()),
      workspaceMembersProvider.overrideWith((ref) async => people.all),
      memberNamesProvider.overrideWith((ref) async => {'member-1': 'Anna Design', 'm-mia': 'Mia'}),
    ],
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

/// Presses the button that issues the month of whoever is chosen.
Future<void> _issue(WidgetTester tester) async {
  await tester.ensureVisible(_submit);
  await tester.tap(_submit);
  await tester.pumpAndSettle();
}

void main() {
  group('opened for somebody who left', () {
    testWidgets('it says so and names the other invoice, until a member is chosen', (tester) async {
      await _open(tester, _People()..anna = MemberStatus.exited, DemoMoney(), memberId: 'member-1');
      expect(find.descendant(of: _line, matching: find.text(_left)), findsOneWidget);
      expect(tester.widget<FilledButton>(_submit).onPressed, isNull);

      await tester.tap(find.byKey(const ValueKey('invoice-member-dropdown')));
      await tester.pumpAndSettle();
      expect(find.text('Anna Design'), findsNothing, reason: 'they owe nothing for the month shown');
      await tester.tap(find.text('Mia').last);
      await tester.pumpAndSettle();
      expect(_line, findsNothing);
    });

    testWidgets('to replace a wrong month of theirs, on a phone', (tester) async {
      final money = await seededMoney(matched: false);
      await _open(
        tester,
        _People()..anna = MemberStatus.exited,
        money,
        replaces: money.invoices.single,
        size: const Size(390, 844),
      );
      expect(find.byKey(const ValueKey('invoice-replaces-banner')), findsOneWidget);
      expect(find.descendant(of: _line, matching: find.text(_left)), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('a member, and nobody, is told nothing', (tester) async {
    await _open(tester, _People(), DemoMoney(), memberId: 'member-1');
    expect(_line, findsNothing);
    Navigator.of(tester.element(_submit)).pop();
    await tester.pumpAndSettle();
    await _open(tester, _People()..anna = MemberStatus.exited, DemoMoney());
    expect(_submit, findsOneWidget);
    expect(_line, findsNothing);
  });

  group('refused by the server', () {
    testWidgets('because they left meanwhile: the same sentence', (tester) async {
      final people = _People();
      await _open(tester, people, _Refusing(() => people.anna = MemberStatus.exited), memberId: 'member-1');
      await _issue(tester);
      expect(find.text(_left), findsOneWidget);
      expect(find.text(_general), findsNothing);
    });

    testWidgets('while they are a member: nobody is said to have left', (tester) async {
      await _open(tester, _People(), _Refusing(() {}), memberId: 'member-1');
      await _issue(tester);
      expect(find.text(_left), findsNothing);
      expect(find.text(_general), findsOneWidget);
    });

    testWidgets('and the members cannot be read again: the general sentence', (tester) async {
      final people = _People();
      await _open(tester, people, _Refusing(() => people.unread = true), memberId: 'member-1');
      await _issue(tester);
      expect(find.text(_left), findsNothing);
      expect(find.text(_general), findsOneWidget);
    });
  });
}
