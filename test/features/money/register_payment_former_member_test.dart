// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Register a payment" offers, beside the active members, who left and is still a customer, with until when they were a
// member; nobody else who left. What is said afterwards tells who confirms it.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/application/record_payment.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/presentation/widgets/register_payment_sheet.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart' show billingCustomersReadableProvider;
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/money_command_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

/// Somebody of the business whose membership is [status]; an empty [userId] has no account.
Member _member(String id, MemberStatus status, {bool isOwner = false, String? userId}) => Member(
  id: id,
  workspaceId: 'ws-1',
  userId: userId ?? 'user-$id',
  isAdmin: isOwner,
  isOwner: isOwner,
  status: status,
  subscriptionPct: 50,
);

/// A customer who left in March 2026.
BillingParty _left(String id, String name, {bool archived = false, bool oneTime = false}) => BillingParty(
  subjectId: id,
  revision: 1,
  draft: BillingPartyDraft(company: name),
  status: 'exited',
  formerMember: true,
  leftOn: DateTime(2026, 3, 14),
  archived: archived,
  oneTime: oneTime,
);

const _long = 'Annabelle Christiansen-Oberhuber Interior Architecture and Design Studio';

/// Owen and Mia are here; Anna, Ben (without an account) and the others left, each a customer of another kind or none.
final _members = [
  _member('m-owen', MemberStatus.active, isOwner: true),
  _member('m-mia', MemberStatus.active),
  _member('m-anna', MemberStatus.exited),
  _member('m-ben', MemberStatus.exited, userId: ''),
  _member('m-gone', MemberStatus.exited),
  _member('m-once', MemberStatus.exited),
  _member('m-none', MemberStatus.exited),
];

const _names = {
  'm-owen': 'Owen',
  'm-mia': 'Mia',
  'm-anna': 'Anna Design',
  'm-ben': 'Ben Print',
  'm-gone': 'Gone Studio',
  'm-once': 'Once Only',
  'm-none': 'No Customer',
};

Finder _key(String key) => find.byKey(ValueKey(key));

/// Takes each payment as recorded and keeps whose it is and how much.
class _Payments extends Fake implements Payments {
  final recorded = <(String?, int?)>[];

  @override
  Future<CommandOutcome<PaymentRecorded>> record({
    required String? workspaceId,
    required String? memberId,
    required int? amountCents,
    required DateTime paidOn,
    String note = '',
    PaymentMethod? method,
  }) async {
    recorded.add((memberId, amountCents));
    return const CommandDone(PaymentRecorded(eventId: 'e-1', period: '2026-12'));
  }
}

/// Opens the sheet of the business; answers its customers, whose calls it counts, and its payments.
Future<(FakeBillingCustomerRepository, _Payments)> _open(
  WidgetTester tester, {
  bool readable = true,
  Object? failure,
  List<Member>? members,
  Map<String, String> names = _names,
  Size size = const Size(900, 1400),
}) async {
  final customers = FakeBillingCustomerRepository()
    ..seed('ws-1', _left('m-anna', 'Anna Design'))
    ..seed('ws-1', _left('m-ben', 'Ben Print'))
    ..seed('ws-1', _left('m-gone', 'Gone Studio', archived: true))
    ..seed('ws-1', _left('m-once', 'Once Only', oneTime: true))
    ..failNext = failure;
  final payments = _Payments();
  await pumpApp(
    tester,
    Scaffold(
      body: Consumer(
        builder: (context, ref, _) =>
            TextButton(onPressed: () => showRegisterPaymentSheet(context, ref), child: const Text('open')),
      ),
    ),
    size: size,
    overrides: [
      ...standardTestOverrides(),
      paymentsProvider.overrideWithValue(payments),
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      billingCustomersReadableProvider.overrideWithValue(readable),
      workspaceMembersProvider.overrideWith((ref) async => members ?? _members),
      memberNamesProvider.overrideWith((ref) async => names),
      myMemberProvider.overrideWith((ref) async => _members.first),
    ],
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return (customers, payments);
}

/// Opens the choice of whose payment it is.
Future<void> _choices(WidgetTester tester) async {
  await tester.tap(_key('register-payment-member'));
  await tester.pumpAndSettle();
}

/// Registers 42.00 for the member [id].
Future<void> _register(WidgetTester tester, String id) async {
  await _choices(tester);
  await tester.tap(_key('register-payment-member-$id').last);
  await tester.pumpAndSettle();
  await tester.enterText(_key('register-payment-amount'), '42');
  await tester.pumpAndSettle();
  await tester.tap(_key('register-payment-submit'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a payment is registered for a customer who left, and nobody else who left is offered', (tester) async {
    final (_, payments) = await _open(tester);
    await _choices(tester);
    expect(find.text('Anna Design · Was a member until March 2026'), findsOneWidget);
    expect(find.text('Ben Print · Was a member until March 2026'), findsOneWidget);
    expect(find.text('Mia'), findsOneWidget);
    for (final absent in ['Gone Studio', 'Once Only', 'No Customer']) {
      expect(find.textContaining(absent), findsNothing, reason: absent);
    }
    await tester.tapAt(const Offset(2, 2));
    await tester.pumpAndSettle();
    await _register(tester, 'm-anna');
    expect(payments.recorded, [('m-anna', 4200)]);
    expect(find.text(_en.registerPaymentDoneLeft), findsOneWidget, reason: 'nobody says that Anna confirms it');
  });

  testWidgets('who left without an account is not said to be waited for, and a member still confirms theirs', (tester) async {
    await _open(tester);
    await _register(tester, 'm-ben');
    expect(find.text(_en.registerPaymentDoneNoAccount), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _open(tester);
    await _register(tester, 'm-mia');
    expect(find.text(_en.registerPaymentDone), findsOneWidget);
  });

  testWidgets('where the customers may not be read, nobody who left is offered and they are not asked for', (tester) async {
    final (customers, _) = await _open(tester, readable: false);
    await _choices(tester);
    expect(find.text('Mia'), findsOneWidget);
    expect(find.textContaining('Was a member'), findsNothing);
    expect(customers.calls, isEmpty);
  });

  testWidgets('while nobody has left the customers are not asked for', (tester) async {
    final (customers, _) = await _open(tester, members: _members.take(2).toList());
    expect(_key('register-payment-member'), findsOneWidget);
    expect(customers.calls, isEmpty);
  });

  testWidgets('customers that cannot be read are said, never left out, and Retry reads them again', (tester) async {
    await _open(tester, failure: Exception('no connection'));
    expect(_key('register-payment-member'), findsNothing);
    await tester.tap(find.text(_en.commonRetry));
    await tester.pumpAndSettle();
    await _choices(tester);
    expect(find.text('Anna Design · Was a member until March 2026'), findsOneWidget);
  });

  testWidgets('a long name fits a phone, chosen or in the list', (tester) async {
    await _open(tester, names: {..._names, 'm-anna': _long}, size: const Size(390, 844));
    await _choices(tester);
    expect(find.text('$_long · Was a member until March 2026'), findsOneWidget);
    await tester.tap(_key('register-payment-member-m-anna').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining(_long), findsOneWidget);
  });
}
