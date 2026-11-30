// SPDX-License-Identifier: AGPL-3.0-or-later
// #4529 — the Demo keeps the service categories under the rules the server applies: a business starts with none, a name for every
// category, an active name kept once (case-folded), a code that never moves, nothing deleted, a retired one not offered.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/money/providers/service_category_providers.dart' show InMemoryServiceCategories;
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

Matcher _refused(String detail) =>
    throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkx04).having((e) => e.details, 'details', detail));

void main() {
  test('a business starts with no category', () async {
    expect(await InMemoryServiceCategories().categories('ws'), isEmpty);
  });

  test('a new category has a name of at most forty characters, kept once among the active ones', () async {
    final repo = InMemoryServiceCategories();
    await expectLater(repo.save('ws', label: ' ', requestId: 'r1'), _refused('label_required'));
    await expectLater(repo.save('ws', label: 'x' * 41, requestId: 'r1'), _refused('label_too_long'));
    await repo.save('ws', label: 'Massages', requestId: 'r2');
    await expectLater(repo.save('ws', label: ' MASSAGES ', requestId: 'r3'), _refused('label_taken'));
  });

  test('a retired category frees its name; bringing it back meets an active one of the same name', () async {
    final repo = InMemoryServiceCategories();
    final first = await repo.save('ws', label: 'Massages', requestId: 'r1');
    await repo.setRetired('ws', first.id, retired: true, requestId: 'r2');
    final second = await repo.save('ws', label: 'massages', requestId: 'r3');
    expect(second.id, isNot(first.id));
    await expectLater(repo.setRetired('ws', first.id, retired: false, requestId: 'r4'), _refused('label_taken'));
  });

  test('a rename keeps the code; an unknown category is refused; the workspaces are apart', () async {
    final repo = InMemoryServiceCategories();
    final rooms = await repo.save('ws', label: 'Rooms', requestId: 'r1');
    final renamed = await repo.save('ws', id: rooms.id, label: 'Meeting rooms', requestId: 'r2');
    expect(renamed.code, rooms.code);
    await expectLater(repo.save('ws', id: 'nope', label: 'x', requestId: 'r3'), _refused('service_category_unknown'));
    expect(await repo.categories('other'), isEmpty);
  });
}
