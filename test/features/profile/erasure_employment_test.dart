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
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../members/employment_kit.dart';

/// The reader of the tests, who erases their own membership.
const _me = 'member-1';

/// Asks for the preview as the privacy page does, and shows it.
Future<ErasurePreview> _preview(WidgetTester t, CountingEmployment kept, {bool on = true}) async {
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
      myMemberProvider.overrideWith(
        (ref) async => const Member(
          id: _me,
          workspaceId: space,
          userId: 'user-1',
          isAdmin: false,
          isOwner: false,
          status: MemberStatus.active,
          subscriptionPct: 100,
        ),
      ),
    ],
  );
  final preview = await previewErasureOrNull(ref, space);
  expect(preview, isNotNull);
  await t.pumpWidget(const SizedBox.shrink());
  return preview!;
}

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
