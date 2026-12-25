// SPDX-License-Identifier: AGPL-3.0-or-later
// #4512 — the Demo keeps the expense categories under the rules the server applies: the five a business starts with, a name for every
// category that is not built in, an active name kept once (case-folded), a code that never moves, nothing deleted, retired not offered.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/money/providers/expense_category_providers.dart' show InMemoryExpenseCategories;
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

Matcher _refused(String detail) =>
    throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkx01).having((e) => e.details, 'details', detail));

void main() {
  test('the usual VAT is kept, left alone when it is not sent, and refused out of range by its field', () async {
    final repo = InMemoryExpenseCategories();
    final made = await repo.save('w', label: 'Fuel', vat: (ratePercent: 20, deductiblePercent: 80), requestId: 'r1');
    final renamed = await repo.save('w', id: made.id, label: 'Diesel', requestId: 'r2');
    expect((renamed.vatRatePercent, renamed.deductiblePercent), (20.0, 80.0));
    await expectLater(
      repo.save('w', id: made.id, label: 'Diesel', vat: (ratePercent: 20, deductiblePercent: 101), requestId: 'r3'),
      throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkg11).having((e) => e.details, 'details', contains('deductible_percent'))),
    );
    final off = await repo.save('w', id: made.id, label: 'Diesel', vat: (ratePercent: null, deductiblePercent: 0), requestId: 'r4');
    expect((off.vatRatePercent, off.deductiblePercent), (null, 0.0));
  });

  test('a business starts with seven active categories and the retired scheduled', () async {
    final all = await InMemoryExpenseCategories().categories('ws');
    expect([for (final c in all) c.code], ['coffee', 'supplies', 'equipment', 'rent', 'subscriptions', 'bank_charges', 'other', 'scheduled']);
    expect([for (final c in all) c.retired], [false, false, false, false, false, false, false, true]);
    expect(all.every((c) => c.builtIn && c.label.isEmpty), isTrue);
  });

  test('a new category has a name, kept once among the active ones', () async {
    final repo = InMemoryExpenseCategories();
    await expectLater(repo.save('ws', label: ' ', requestId: 'r1'), _refused('label_required'));
    final made = await repo.save('ws', label: 'Cleaning', requestId: 'r2');
    expect(made.builtIn, isFalse);
    await expectLater(repo.save('ws', label: ' CLEANING ', requestId: 'r3'), _refused('label_taken'));
  });

  test('a retired category frees its name; bringing it back meets an active one of the same name', () async {
    final repo = InMemoryExpenseCategories();
    final first = await repo.save('ws', label: 'Cleaning', requestId: 'r1');
    await repo.setRetired('ws', first.id, retired: true, requestId: 'r2');
    final second = await repo.save('ws', label: 'cleaning', requestId: 'r3');
    expect(second.id, isNot(first.id));
    await expectLater(repo.setRetired('ws', first.id, retired: false, requestId: 'r4'), _refused('label_taken'));
  });

  test('a rename keeps the code; an unknown category is refused; the workspaces are apart', () async {
    final repo = InMemoryExpenseCategories();
    final coffee = (await repo.categories('ws')).first;
    final renamed = await repo.save('ws', id: coffee.id, label: 'Tea and coffee', requestId: 'r1');
    expect(renamed.code, 'coffee');
    await expectLater(repo.save('ws', id: 'nope', label: 'x', requestId: 'r2'), _refused('expense_category_unknown'));
    expect((await repo.categories('other')).first.label, isEmpty);
  });
}
