// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Before somebody erases their membership they read that the bank account of their pay goes and that their terms of
// employment stay; without either, or with the feature off, neither is named.
import 'package:deskilo/features/members/domain/employment_overview.dart';
import 'package:deskilo/features/members/domain/employment_repository.dart';
import 'package:deskilo/features/profile/application/rights_requests.dart';
import 'package:deskilo/features/profile/domain/rights_request.dart';
import 'package:deskilo/features/profile/presentation/widgets/erasure_preview_view.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../members/employment_kit.dart';

/// The reader of the tests, who erases their own membership.
const _me = 'member-1';

/// The reader's membership of the business of the tests.
const _mine = Member(
  id: _me,
  workspaceId: space,
  userId: 'user-1',
  isAdmin: false,
  isOwner: false,
  status: MemberStatus.active,
);

/// A business of the reader, with what is switched on in it.
Workspace _business(String id, {Map<String, dynamic> features = const {}}) => Workspace(
  id: id,
  name: 'Business $id',
  countryCode: 'DE',
  currencyCode: 'EUR',
  timezone: 'Europe/Berlin',
  inviteCode: 'code-$id',
  featureFlags: features,
);

/// Asks for the preview of the business of the tests as the privacy page does, while the business [open] is the open one.
/// [on] says what is on in the open one, [kept] holds what the business of the tests knows.
Future<ErasurePreview> _preview(WidgetTester t, CountingEmployment kept, {bool on = true, String open = space}) async {
  late WidgetRef ref;
  await pumpEmployment(
    t,
    kept,
    Consumer(
      builder: (_, r, _) {
        ref = r;
        return const SizedBox.shrink();
      },
    ),
    on: on,
    more: [
      currentWorkspaceProvider.overrideWith((ref) async => _business(open)),
      myWorkspacesProvider.overrideWith((ref) async => [_business(open), if (open != space) _business(space, features: _employing)]),
      myMembershipsProvider.overrideWith((ref) async => const [_mine]),
      myMemberProvider.overrideWith((ref) async => open == space ? _mine : null),
    ],
  );
  final preview = await previewErasureOrNull(ref, space);
  expect(preview, isNotNull);
  await t.pumpWidget(const SizedBox.shrink());
  return preview!;
}

/// The switches of a business that keeps employees, as its row holds them.
final _employing = <String, dynamic>{for (final f in WorkspaceFeature.values) f.name: true};

/// The names of [stores].
List<String> _names(List<ErasureStore> stores) => [for (final s in stores) s.store];

void main() {
  testWidgets('the account is among what goes, the terms among what stays', (t) async {
    final kept = CountingEmployment((_) => EmploymentReach.whole);
    await seedTerms(kept, memberId: _me);
    await kept.store.saveAccount(
      space,
      const EmploymentChange(memberId: _me, follows: 0, requestId: 'seed-account'),
      holder: 'Ada',
      iban: 'DE02120300000000202051',
      bic: '',
    );
    final preview = await _preview(t, kept);
    expect(_names(preview.removed), contains('employee_bank_account'));
    expect(_names(preview.retained), contains('employment_terms'));
    await pumpEmployment(t, kept, SingleChildScrollView(child: ErasurePreviewView(preview: preview)));
    expect(find.text('• The bank account your pay goes to, with every earlier one'), findsOneWidget);
    expect(find.text('• Your terms of employment, which the business keeps'), findsOneWidget);
  });

  testWidgets('a business that is not the open one is asked for what is on in it', (t) async {
    final kept = CountingEmployment((_) => EmploymentReach.whole);
    await seedTerms(kept, memberId: _me);
    // the open one keeps no employees, the one the person leaves does
    final preview = await _preview(t, kept, on: false, open: 'ws-9');
    expect(_names(preview.retained), contains('employment_terms'));
  });

  testWidgets('nothing kept is not named, and with the feature off nothing is asked', (t) async {
    final kept = CountingEmployment((_) => EmploymentReach.whole);
    final none = await _preview(t, kept);
    expect(_names([...none.removed, ...none.retained]), isNot(contains(startsWith('employ'))));
    final before = kept.reads;
    final off = await _preview(t, kept, on: false);
    expect(_names([...off.removed, ...off.retained]), isNot(contains(startsWith('employ'))));
    expect(kept.reads, before);
  });

  testWidgets('when the employment cannot be read, both are named', (t) async {
    final kept = CountingEmployment((_) => EmploymentReach.whole)..readError = StateError('down');
    final preview = await _preview(t, kept);
    expect(_names(preview.removed), contains('employee_bank_account'));
    expect(_names(preview.retained), contains('employment_terms'));
  });
}
