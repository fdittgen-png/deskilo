// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/till_bill_commands.dart';
import '../domain/till_bill.dart';
import 'bank_statement_providers.dart' show shownWithSupplierNames;
import 'till_drawer_providers.dart' show tillBillsRepositoryProvider;

/// The money that left the drawers of a business for a bill and is not recorded as its payment yet, the oldest first. The
/// suppliers are invented while the app is filmed.
final tillBillsWaitingProvider = FutureProvider.autoDispose.family<List<TillBillWaiting>, String>(
  (ref, workspaceId) => shownWithSupplierNames(
    ref,
    workspaceId,
    ref.watch(tillBillsRepositoryProvider).waiting(workspaceId),
    (sent, named) => [for (final b in sent) b.called(named(b.supplier))],
  ),
  retry: (_, _) => null,
  name: 'tillBillsWaitingProvider',
);

/// What a person decides about a bill paid from the drawer.
final tillBillCommandsProvider = Provider<TillBillCommands>(
  (ref) => TillBillCommands(ref.watch(tillBillsRepositoryProvider)),
  name: 'tillBillCommandsProvider',
);
