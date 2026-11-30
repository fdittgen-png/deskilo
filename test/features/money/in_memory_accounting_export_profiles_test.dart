// SPDX-License-Identifier: AGPL-3.0-or-later
// #4532 — the Demo keeps the accounting export profiles under the rules the server applies: the numbers checked, one active profile per
// issuer, target and format, two issuers apart, a retired one freeing its place, nothing deleted.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/money/domain/accounting_export_profile.dart';
import 'package:deskilo/features/money/providers/accounting_export_profile_providers.dart' show InMemoryAccountingExportProfiles;
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

Matcher _refused(String detail) =>
    throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkx05).having((e) => e.details, 'details', detail));

const _numbers = DatevProfileSettings(consultantNumber: '1234567', clientNumber: '12345', costCentre: 'BER');

void main() {
  test('a business starts with no profile; a second DATEV export reads the numbers kept, none typed again', () async {
    final repo = InMemoryAccountingExportProfiles();
    expect(await repo.profiles('ws'), isEmpty);
    final made = await repo.save('ws', settings: _numbers, requestId: 'r1');
    final next = (await repo.profiles('ws')).single;
    expect(next.id, made.id);
    expect((next.settings.consultantNumber, next.settings.clientNumber, next.settings.costCentre), ('1234567', '12345', 'BER'));
  });

  test('two issuers keep their own profiles, and one issuer only one', () async {
    final repo = InMemoryAccountingExportProfiles();
    await repo.save('ws', siteId: 'berlin', settings: _numbers, requestId: 'r1');
    await repo.save('ws', siteId: 'hamburg', settings: const DatevProfileSettings(consultantNumber: '7654321', clientNumber: '54321'), requestId: 'r2');
    final all = await repo.profiles('ws');
    expect({for (final p in all) p.siteId: p.settings.consultantNumber}, {'berlin': '1234567', 'hamburg': '7654321'});
    await expectLater(repo.save('ws', siteId: 'berlin', settings: _numbers, requestId: 'r3'), _refused('profile_taken'));
  });

  test('the numbers are checked as the server checks them', () async {
    final repo = InMemoryAccountingExportProfiles();
    await expectLater(repo.save('ws', settings: const DatevProfileSettings(consultantNumber: '12345678', clientNumber: '1'), requestId: 'r1'), _refused('consultant_number'));
    await expectLater(repo.save('ws', settings: const DatevProfileSettings(consultantNumber: '1', clientNumber: 'ab'), requestId: 'r2'), _refused('client_number'));
    await expectLater(repo.save('ws', settings: const DatevProfileSettings(consultantNumber: '1', clientNumber: '1', accountLength: 9), requestId: 'r3'), _refused('account_length'));
  });

  test('the numbers of a profile are changed in place; a retired one frees its place and cannot come back over another', () async {
    final repo = InMemoryAccountingExportProfiles();
    final first = await repo.save('ws', settings: _numbers, requestId: 'r1');
    final changed = await repo.save('ws', id: first.id, settings: const DatevProfileSettings(consultantNumber: '1234567', clientNumber: '99999'), requestId: 'r2');
    expect(changed.id, first.id);
    expect(changed.settings.clientNumber, '99999');
    await repo.setRetired('ws', first.id, retired: true, requestId: 'r3');
    final second = await repo.save('ws', settings: _numbers, requestId: 'r4');
    expect(second.id, isNot(first.id));
    await expectLater(repo.setRetired('ws', first.id, retired: false, requestId: 'r5'), _refused('profile_taken'));
    await expectLater(repo.save('ws', id: 'nope', settings: _numbers, requestId: 'r6'), _refused('accounting_export_profile_unknown'));
  });
}
