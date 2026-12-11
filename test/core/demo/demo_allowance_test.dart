// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4843 -- an accepted request for extra half-days grants them, as
// respond_to_event inserts into quota_extensions on a server (0101): the
// member's statement counts them in what is left of the month's allowance
// (member_statement: included + granted - used, floored at 0), and what the
// member holds counts them too.
import 'package:deskilo/core/demo/data/fixture_clock.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/providers/event_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/use_catalogue_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DemoFixture fixture;
  late ProviderContainer container;

  setUp(() {
    fixture = DemoFixture.build();
    container = ProviderContainer(overrides: demoOverrides(fixture))
      ..listen(currentWorkspaceProvider, (_, _) {});
  });
  tearDown(() => container.dispose());

  test('accepting Bruno\'s request for 4 extra half-days grows his allowance '
      'left and what he holds by 4', () async {
    await container.read(currentWorkspaceProvider.future);
    final period = currentPeriod(kTestNow);
    expect(period, '2026-05');
    const held = (workspaceId: 'ws-1', memberId: 'member-2');

    final before = (await container.read(
      memberStatementProvider('member-2', period).future,
    ))!;
    final heldBefore =
        (await container.read(heldUsesProvider(held).future))
            .left[PriceUnit.halfDay] ??
        0;
    expect(before.grantedHalfDays, 0);
    expect(
      before.capHalfDays,
      greaterThan(0),
      reason: 'Bruno holds a 50% share',
    );

    final events = container.read(eventRepositoryProvider);
    final request = (await events.fetchEvent('demo-quota'))!;
    expect(
      (request.type, request.subjectMemberId, request.payload['half_days']),
      (EventType.quota, 'member-2', 4),
    );
    await events.respond('demo-quota', accept: true);
    container
      ..invalidate(memberStatementProvider)
      ..invalidate(heldUsesProvider);

    final after = (await container.read(
      memberStatementProvider('member-2', period).future,
    ))!;
    final heldAfter =
        (await container.read(heldUsesProvider(held).future))
            .left[PriceUnit.halfDay] ??
        0;
    expect(after.grantedHalfDays, 4);
    expect(after.remainingHalfDays, before.remainingHalfDays + 4);
    expect(
      after.remainingHalfDays,
      after.includedHalfDays + after.grantedHalfDays - after.usedHalfDays,
    );
    expect(heldAfter, heldBefore + 4);
  });
}
