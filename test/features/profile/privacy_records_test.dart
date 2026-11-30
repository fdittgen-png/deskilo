// SPDX-License-Identifier: AGPL-3.0-or-later
// #4534 — the privacy records' rules before the server is asked, and the commands over the in-memory store the Demo and the tests use:
// a name and a basis are required and bounded, a period is 1 to 1200 months or none, a refusal comes back as its reason, a store names an
// active policy of its business, a record is retired and brought back.
import 'package:deskilo/features/profile/application/privacy_record_commands.dart';
import 'package:deskilo/features/profile/data/in_memory_privacy_record_repository.dart';
import 'package:deskilo/features/profile/domain/privacy_records.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a policy names itself and its basis; its period is 1 to 1200 months, or none', () {
    expect(retentionPolicyProblem('Contracts', '120', 'Commercial code'), isNull);
    expect(retentionPolicyProblem('Claims', '', 'Limitation'), isNull);
    expect(retentionPolicyProblem(' ', '12', 'x'), PrivacyRecordProblem.name);
    expect(retentionPolicyProblem('x' * 121, '12', 'x'), PrivacyRecordProblem.name);
    expect(retentionPolicyProblem('A', '0', 'x'), PrivacyRecordProblem.period);
    expect(retentionPolicyProblem('A', '1201', 'x'), PrivacyRecordProblem.period);
    expect(retentionPolicyProblem('A', 'ten', 'x'), PrivacyRecordProblem.period);
    expect(retentionPolicyProblem('A', '12', ''), PrivacyRecordProblem.text);
    expect(dataStoreProblem('Files', 'Memberships'), isNull);
    expect(dataStoreProblem('Files', 'x' * 501), PrivacyRecordProblem.text);
  });

  test('the commands keep, refuse with a reason, retire and bring back', () async {
    final repo = InMemoryPrivacyRecords();
    final commands = PrivacyRecordCommands(repo);
    expect(await commands.savePolicy('ws', name: 'Contracts', periodText: '120', basis: 'Commercial code'), isNull);
    expect(await commands.savePolicy('ws', name: 'Forever', periodText: '0', basis: 'x'), PrivacyRecordProblem.period);
    final policy = (await repo.policies('ws')).single;

    expect(await commands.saveStore('ws', name: 'Files', purpose: 'Memberships', policyId: policy.id), isNull);
    expect(await commands.saveStore('ws', name: 'Leak', purpose: 'x', policyId: 'other-business-policy'), PrivacyRecordProblem.policy);

    expect(await commands.setPolicyRetired('ws', policy.id, retired: true), isNull);
    expect((await repo.policies('ws')).single.retired, isTrue);
    final store = (await repo.stores('ws')).single;
    expect(store.policyId, policy.id, reason: 'a store keeps the policy it named');
    expect(
      await commands.saveStore('ws', id: store.id, name: 'Member files', purpose: 'Memberships', policyId: policy.id),
      isNull,
      reason: 'a store already naming a retired policy keeps naming it',
    );
    expect(await commands.saveStore('ws', name: 'Mailing', purpose: 'News', policyId: policy.id), PrivacyRecordProblem.policy);

    expect(await commands.setPolicyRetired('ws', policy.id, retired: false), isNull);
    expect(await commands.setStoreRetired('ws', store.id, retired: true), isNull);
    expect((await repo.stores('ws')).single.retired, isTrue);
  });

  test('the Demo starts with two policies and the stores that follow them', () async {
    final repo = InMemoryPrivacyRecords.starter('demo');
    final policies = await repo.policies('demo');
    expect(policies.map((p) => p.periodMonths), [120, null]);
    expect((await repo.stores('demo')).map((s) => s.policyId).toSet(), policies.map((p) => p.id).toSet());
  });
}
