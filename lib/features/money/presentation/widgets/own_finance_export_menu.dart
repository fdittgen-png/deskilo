// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2557 C3 — Me › Finances: one export entry per workspace my documents
// or my payments come from. Each entry writes that workspace's documents, as the overview
// read them on its host, and (C7) all its payments to one CSV file, and
// hands it to the platform's truthful delivery. A file is never a payment or a delivery confirmation,
// and no document is changed by exporting it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/files/file_delivery.dart';
import '../../../../core/files/file_delivery_notice.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/kit/choice_menu.dart';
import '../../domain/account_activity.dart';
import '../../domain/finance_overview.dart';
import '../../domain/own_finance_csv.dart';
import '../../providers/account_activity_providers.dart';
import '../../providers/finance_overview_provider.dart';

class OwnFinanceExportMenu extends ConsumerWidget {
  const OwnFinanceExportMenu({super.key, required this.overview});

  /// Every document read, all workspaces; each entry exports one of them.
  final FinanceOverview overview;

  /// Writes [documents] to one CSV file named after [label] and hands it
  /// to the platform's truthful delivery; a host that did not answer is
  /// noted inside the file. The workspace entries and a row's Export
  /// (#2557 C4) both go through here. With [paymentsOf] (C7, a workspace
  /// entry), every payment of that workspace is read again on its own
  /// source and written after the documents; the account changing while
  /// they are read writes no file at all.
  static Future<void> export(
    BuildContext context,
    WidgetRef ref, {
    required FinanceOverview documents,
    required String label,
    String? paymentsOf,
  }) async {
    final payments = paymentsOf == null
        ? null
        : await ref
              .read(financeOverviewProvider.notifier)
              .paymentsOf(paymentsOf);
    if (paymentsOf != null && payments == null) return;
    if (!context.mounted) return;
    final bytes = ownFinanceCsv(documents, payments: payments);
    final name = ownFinanceCsvName(label, ref.read(clockProvider).now());
    Future<void> deliver() async {
      final delivery = await deliverFile(
        context,
        ref,
        bytes: bytes,
        fileName: name,
      );
      if (!context.mounted) return;
      announceFileDelivery(context, delivery, retry: deliver);
    }

    await deliver();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    // A workspace I only paid in (no invoice) has its entry too: its
    // payments on a connected host, or on the personal home.
    final home = ref
        .watch(accountActivityProvider(AccountActivityKind.payments))
        .value;
    final workspaces = overview.workspacesWith(home ?? const []);
    if (workspaces.isEmpty) return const SizedBox.shrink();
    return ChoiceMenuButton<(String, String)>(
      key: const ValueKey('my-finances-export'),
      icon: const Icon(Icons.download_outlined),
      tooltip: l10n.myFinancesExport,
      onSelected: (w) => export(
        context,
        ref,
        documents: overview.inWorkspace(w.$1),
        label: w.$2.isEmpty ? w.$1 : w.$2,
        paymentsOf: w.$1,
      ),
      choices: () => [
        for (final w in workspaces)
          MenuChoice(
            key: ValueKey('my-finances-export-${w.$1}'),
            value: w,
            label: l10n.myFinancesExportWorkspace(w.$2.isEmpty ? w.$1 : w.$2),
          ),
      ],
    );
  }
}
