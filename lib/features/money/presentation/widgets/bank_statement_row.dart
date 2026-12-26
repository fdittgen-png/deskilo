// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two parts every list of bank statements is made of: one statement as a
// row, and the way to import another with what the last import came to.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../domain/bank/bank_records.dart';
import '../../providers/bank_statement_providers.dart';
import '../bank_labels.dart';
import '../invoice_actions.dart' show savePdfToDownloads;
import 'bank_import_flow.dart';
import 'bank_notice.dart';

/// The account and the days of [statement], as every place names it.
String bankStatementName(BuildContext context, StoredBankStatement statement) {
  final day = appFormatOf(context).dates(DateShape.date);
  return context.l10n.bankStatementPeriod(statement.account, day.format(statement.from), day.format(statement.to));
}

/// One imported statement: its account and days, how many movements it has and how many are to do, and its file.
class BankStatementRow extends ConsumerWidget {
  const BankStatementRow({
    required this.workspaceId,
    required this.statement,
    required this.selected,
    required this.onOpen,
    super.key,
  });

  final String workspaceId;
  final StoredBankStatement statement;

  /// Whether its movements are open beside the list.
  final bool selected;

  /// Opens its movements.
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final s = statement;
    return ListTile(
      key: ValueKey('bank-statement-${s.id}'),
      contentPadding: EdgeInsets.zero,
      selected: selected,
      leading: const Icon(Icons.receipt_long_outlined),
      title: Text(bankStatementName(context, s)),
      subtitle: Text(
        '${bankFormatLabel(l10n, s.format)} · '
        '${l10n.bankStatementCounts(s.lineCount, s.openCount)}',
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // #2380 — the file as it was imported.
          if (s.sourceSha256.isNotEmpty)
            IconButton(
              key: ValueKey('bank-statement-original-${s.id}'),
              tooltip: l10n.bankStatementOriginal,
              icon: const Icon(Icons.download_outlined),
              onPressed: () => _original(context, ref),
            ),
          const Icon(Icons.chevron_right),
        ],
      ),
      onTap: onOpen,
    );
  }

  /// Hands the person the file the statement was read from.
  Future<void> _original(BuildContext context, WidgetRef ref) async {
    final bytes = await ref.read(bankImportCommandsProvider).original(workspaceId, statement);
    if (!context.mounted) return;
    await savePdfToDownloads(
      context,
      ref,
      bytes: bytes,
      fileName: statement.fileName.isEmpty ? statement.sourceSha256 : statement.fileName,
    );
  }
}

/// The button that imports a statement, for who may, and under it what the last import did or why it did not.
class BankImportPart extends ConsumerWidget {
  const BankImportPart({
    required this.workspaceId,
    required this.currency,
    required this.canMatch,
    required this.onMap,
    super.key,
  });

  final String workspaceId;
  final String currency;

  /// Whether the person may import: only who may match money in.
  final bool canMatch;

  /// Opens the movements of the statement just imported; null where the place has no such door.
  final ValueChanged<String>? onMap;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      if (canMatch)
        FilledButton.icon(
          key: const ValueKey('bank-import'),
          onPressed: () => BankImportFlow(ref, workspaceId: workspaceId, currency: currency).run(context),
          icon: const Icon(Icons.upload_file_outlined),
          label: Text(context.l10n.bankImportAction),
        ),
      // #5136 -- what the import did, or why it did not: here, where it is seen
      BankNoticeRegion(workspaceId: workspaceId, onMap: onMap),
    ],
  );
}
