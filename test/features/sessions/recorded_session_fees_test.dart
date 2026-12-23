// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The fees of freelance teachers while the app is being filmed: the supplier and the teacher have the invented names of
// their own pages, the amounts stay, and a page that stands open drops the names of before.
import 'dart:async';

import 'package:deskilo/core/privacy/recording_privacy.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/sessions/presentation/session_fee_statements_screen.dart';
import 'package:deskilo/features/sessions/providers/session_booking_providers.dart' show sessionBookingPortProvider;
import 'package:deskilo/features/sessions/providers/session_fee_providers.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart'
    show SupplierPartyMember, SupplierRepository;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/recording_switch.dart';

/// A line of Ana's lesson, and one written by hand.
const _lines = [
  SessionFeeLine(
    id: 'l1',
    kind: FeeLineKind.session,
    feeMinor: 6000,
    practitionerId: 'p-ana',
    practitionerName: 'Ana Vraie',
    serviceName: 'Yoga',
  ),
  SessionFeeLine(id: 'l2', kind: FeeLineKind.adjustment, feeMinor: 1200, label: 'Travel of Ana Vraie'),
];

/// The fees of one supplier that sends Ana, read again only once [gate] lets them.
class _Fees implements SessionFeePort {
  Completer<void>? gate;

  @override
  Future<FeeStatementsRead> statements(String workspaceId, {DateTime? day, String? supplierId}) async {
    await gate?.future;
    return FeeStatementsRead(
      statements: [
        SessionFeeStatement(
          id: 'st',
          supplierId: 'sup',
          supplierName: 'Vraie Studio',
          periodStart: DateTime(2026, 11),
          periodEnd: DateTime(2026, 12),
          currency: 'EUR',
          confirmed: false,
          revision: 4,
          lines: _lines,
          totalMinor: 7200,
          toSettle: [
            FeeSessionToSettle(
              sessionId: 'x',
              revision: 2,
              practitionerId: 'p-ana',
              practitionerName: 'Ana Vraie',
              serviceName: 'Yoga',
              day: DateTime(2026, 11, 3),
              startsAt: DateTime(2026, 11, 3, 9),
              reason: FeeSettleReason.noRule,
            ),
          ],
        ),
      ],
      suppliers: const [FeeSupplier(id: 'sup', name: 'Vraie Studio', teachers: ['Ana Vraie'])],
    );
  }

  @override
  Future<List<MyFeeStatement>> mine(String workspaceId) async => [
    MyFeeStatement(
      id: 'st',
      periodStart: DateTime(2026, 11),
      periodEnd: DateTime(2026, 12),
      currency: 'EUR',
      totalMinor: 7200,
      lines: _lines,
    ),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The suppliers of a business, one of them a member of it.
class _Suppliers implements SupplierRepository {
  @override
  Future<List<SupplierPartyMember>> fetchPartyMembers(String workspaceId) async => const [
    SupplierPartyMember(supplierId: 'sup', personId: 'n-sup', memberId: 'm-sup'),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The teachers everybody may see: none are needed beside the practitioners.
class _Bookings implements SessionBookingPort {
  @override
  Future<Map<String, SessionTeacher>> teachers(String workspaceId) async => const {};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Ana, a member of the business.
InMemorySessionResources _resources() => InMemorySessionResources(
  offered: (_, _) async => true,
  practitioners: const {
    'ws-1': [SessionPractitioner(id: 'p-ana', displayName: 'Ana Vraie', memberId: 'm-ana', linkedToMember: true)],
  },
);

/// What [provider] of [container] answers, listened to as a page does.
Future<T> _read<T>(ProviderContainer container, FutureProvider<T> provider) {
  container.listen(provider, (_, _) {});
  return container.read(provider.future);
}

/// Lets the reads of a page answer.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  final ana = recordingName('m-ana', 'Ana Vraie');
  final supplier = recordingName('m-sup', 'Vraie Studio');

  test('a filmed statement names the supplier and the teacher as their own pages do, and keeps its amounts', () async {
    final c = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        recordingSwitch(start: true).override,
        sessionFeePortProvider.overrideWithValue(_Fees()),
        supplierRepositoryProvider.overrideWithValue(_Suppliers()),
        sessionResourceRepositoryProvider.overrideWithValue(_resources()),
        sessionBookingPortProvider.overrideWithValue(_Bookings()),
      ],
    );
    for (final read in [
      await _read(c, sessionFeeMonthProvider((workspaceId: 'ws-1', month: DateTime(2026, 11)))),
      await _read(c, supplierFeesProvider((workspaceId: 'ws-1', supplierId: 'sup'))),
    ]) {
      expect(read.suppliers.single.name, supplier);
      expect(read.suppliers.single.teachers, [ana]);
      final s = read.statements.single;
      expect((s.id, s.supplierId, s.revision, s.totalMinor), ('st', 'sup', 4, 7200));
      expect(s.supplierName, supplier);
      expect(s.toSettle.single.practitionerName, ana);
      expect(s.lines.first.practitionerName, ana);
      expect(s.lines.map((l) => l.feeMinor), [6000, 1200]);
      expect(s.lines.last.practitionerName, isNull);
      expect(s.lines.last.label, startsWith('REF '));
    }
    final mine = (await _read(c, myFeeStatementsProvider('ws-1'))).single;
    expect(mine.lines.first.practitionerName, ana);
    expect(mine.lines.last.label, startsWith('REF '));
  });

  testWidgets('the fees of a month drop the names of before when filming starts, also while they are read', (tester) async {
    final filming = recordingSwitch();
    final fees = _Fees();
    await pumpApp(
      tester,
      SessionFeeStatementsScreen(month: DateTime(2026, 11)),
      size: const Size(1440, 1200),
      overrides: [
        ...standardTestOverrides(sessionResources: _resources()),
        filming.override,
        sessionFeePortProvider.overrideWithValue(fees),
        supplierRepositoryProvider.overrideWithValue(_Suppliers()),
      ],
    );
    await _settle(tester);
    expect(find.text('Vraie Studio'), findsWidgets);

    final gate = fees.gate = Completer<void>();
    ProviderScope.containerOf(tester.element(find.byType(SessionFeeStatementsScreen)), listen: false)
        .read(filming.filming.notifier)
        .turn(on: true);
    await _settle(tester);
    expect(find.textContaining('Vraie'), findsNothing, reason: 'while it reads');
    gate.complete();
    await _settle(tester);
    expect(find.textContaining('Vraie'), findsNothing);
    expect(find.text(supplier), findsWidgets);
  });
}
