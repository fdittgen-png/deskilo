// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4674 -- the billing rules are saved over what was read, in the Demo as on the server (1087): a save over the
// rules as read is kept, a save from rules someone changed meanwhile is refused with DK409 and changes nothing,
// and the same save sent again is no change.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/domain/billing_rules.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

void main() {
  test('a save over the rules as read is kept', () async {
    final money = DemoMoney();
    final read = await money.billing.fetchBillingRules('ws-1');
    final mine = read.copyWith(usageWhenZero: !read.usageWhenZero);
    await money.billing.setBillingRules('ws-1', mine, read: read);
    expect(await money.billing.fetchBillingRules('ws-1'), mine);
  });

  test(
    'a save from rules changed meanwhile is refused and changes nothing',
    () async {
      final money = DemoMoney();
      final read = await money.billing.fetchBillingRules('ws-1');
      final theirs = read.copyWith(subscriptionAuto: !read.subscriptionAuto);
      await money.billing.setBillingRules('ws-1', theirs, read: read);
      await expectLater(
        money.billing.setBillingRules(
          'ws-1',
          read.copyWith(usageAuto: !read.usageAuto),
          read: read,
        ),
        throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dk409)),
      );
      expect(await money.billing.fetchBillingRules('ws-1'), theirs);
    },
  );

  test('the same save sent again is no change', () async {
    final money = DemoMoney();
    final read = await money.billing.fetchBillingRules('ws-1');
    final mine = read.copyWith(
      subscriptionAdvanceDays: BillingRules.maxAdvanceDays,
    );
    await money.billing.setBillingRules('ws-1', mine, read: read);
    await money.billing.setBillingRules('ws-1', mine, read: read);
    expect(await money.billing.fetchBillingRules('ws-1'), mine);
  });
}
