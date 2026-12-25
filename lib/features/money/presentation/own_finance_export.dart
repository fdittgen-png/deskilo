// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2557 C3 — Me › Finances: one file per workspace my documents
// or my payments come from. Each holds that workspace's documents, as the overview
// read them on its host, and (C7) all its payments, as CSV, and
// is handed to the platform's truthful delivery. A file is never a payment or a delivery confirmation,
// and no document is changed by exporting it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/files/file_delivery.dart';
import '../../../core/files/file_delivery_notice.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/me_kit/me_menu.dart';
import '../domain/finance_overview.dart';
import '../domain/own_finance_csv.dart';
import '../providers/finance_overview_provider.dart';

abstract final class OwnFinanceExport {
  /// Writes [documents] to one CSV file named after [label] and hands it
  /// to the platform's truthful delivery; a host that did not answer is
  /// noted inside the file. A business's file and a document's Export
  /// (#2557 C4) both go through here. With [paymentsOf] (C7, a workspace's
  /// file), every payment of that workspace is read again on its own
  /// source and written after the documents; the account changing while
  /// they are read writes no file at all.
  static Future<void> write(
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

  /// Asks which of the [workspaces] (id, name) the file is of, and writes it.
  static Future<void> choose(
    BuildContext context,
    WidgetRef ref, {
    required FinanceOverview documents,
    required List<(String, String)> workspaces,
  }) async {
    String name((String, String) of) => of.$2.isEmpty ? of.$1 : of.$2;
    final l10n = context.l10n;
    final chosen = await MeChoiceSheet.show<(String, String)>(
      context,
      title: l10n.myFinancesExport,
      entries: [
        for (final of in workspaces)
          MeMenuEntry(
            key: ValueKey('my-finances-export-${of.$1}'),
            value: of,
            child: Text(l10n.myFinancesExportWorkspace(name(of))),
          ),
      ],
    );
    if (chosen == null || !context.mounted) return;
    final (of,) = chosen;
    await write(context, ref, documents: documents.inWorkspace(of.$1), label: name(of), paymentsOf: of.$1);
  }
}
