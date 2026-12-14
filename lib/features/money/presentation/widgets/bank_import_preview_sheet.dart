// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5067 -- what a bank file will bring, before anything is written: its format, the account it lands on, its period
// and balances, and each movement with its kind, what it may settle and whether it is already imported. When no
// account of the business is known by the file's account, the person adds it or chooses the account it is of, in the
// same sheet: the file is never a dead end. Import writes the file whole; the same file again adds nothing.
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/bank_import_preview.dart';
import '../../domain/bank/bank_records.dart';
import '../../domain/bank/bank_statement.dart';
import '../bank_labels.dart';

/// Where the file goes: an existing account, or a new one known by the file's account.
sealed class BankImportTarget {
  const BankImportTarget();
}

final class ExistingBankAccount extends BankImportTarget {
  const ExistingBankAccount(this.account);
  final BankAccount account;

  @override
  bool operator ==(Object other) =>
      other is ExistingBankAccount && other.account.id == account.id;

  @override
  int get hashCode => account.id.hashCode;
}

final class NewBankAccount extends BankImportTarget {
  const NewBankAccount();
}

/// The words of a movement's kind.
String bankLineKindLabel(AppLocalizations l10n, BankLineKind kind) =>
    switch (kind) {
      BankLineKind.transfer => l10n.bankLineKindTransfer,
      BankLineKind.instantTransfer => l10n.bankLineKindInstantTransfer,
      BankLineKind.directDebit => l10n.bankLineKindDirectDebit,
  BankLineKind.returnedDirectDebit => l10n.bankLineKindReturnedDirectDebit,
      BankLineKind.card => l10n.bankLineKindCard,
      BankLineKind.cheque => l10n.bankLineKindCheque,
      BankLineKind.cashWithdrawal => l10n.bankLineKindCashWithdrawal,
      BankLineKind.fee => l10n.bankLineKindFee,
    };

/// The preview of [preview] as a form sheet: [onImport] imports into the chosen target and answers null when done or
/// the sentence of its refusal; [accounts] are the business's active accounts a file without a known one may go to.
AppFormSheet bankImportPreviewSheet(
  BuildContext context, {
  required BankImportPreview preview,
  required List<BankAccount> accounts,
  required Future<String?> Function(BankImportTarget target) onImport,
}) {
  final l10n = context.l10n;
  BankImportTarget target = switch (preview.account) {
    final a? => ExistingBankAccount(a),
    null => const NewBankAccount(),
  };
  return AppFormSheet(
    title: l10n.bankPreviewTitle,
    submitLabel: l10n.bankPreviewImport(preview.newLines),
    submitKey: const ValueKey('bank-preview-import'),
    onSubmit: () => onImport(target),
    builder: (context, refresh) => [
      _Fact(
        label: l10n.bankPreviewFormat,
        value: bankFormatLabel(l10n, preview.statement.format),
      ),
      if (preview.account case final known?)
        _Fact(label: l10n.bankPreviewAccount, value: _accountText(known))
      else ...[
        Text(
          l10n.bankPreviewAccountUnknown(preview.statement.account),
          key: const ValueKey('bank-preview-unknown'),
        ),
        const FormGap.small(),
        DropdownButtonFormField<BankImportTarget>(
          key: const ValueKey('bank-preview-account'),
          initialValue: target,
          isExpanded: true,
          decoration: InputDecoration(labelText: l10n.bankPreviewAccount),
          items: [
            DropdownMenuItem(
              value: const NewBankAccount(),
              child: Text(
                l10n.bankPreviewAccountAddNew(preview.statement.account),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            for (final a in accounts)
              DropdownMenuItem(
                value: ExistingBankAccount(a),
                child: Text(_accountText(a), overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) {
            if (v != null) target = v;
            refresh();
          },
        ),
      ],
      const FormGap(),
      ..._balances(context, preview.statement),
      const FormGap(),
      for (final l in preview.lines) _PreviewLine(line: l),
    ],
  );
}

String _accountText(BankAccount a) =>
    a.iban.isEmpty || a.iban == a.name ? a.name : '${a.name} · ${a.iban}';

List<Widget> _balances(BuildContext context, BankStatement s) {
  final l10n = context.l10n;
  final money = appFormatOf(context).moneyIn(s.currency);
  final day = appFormatOf(context).dates(DateShape.date);
  final opening = switch ((s.openingCents, s.derivedOpeningCents)) {
    (final stated?, _) => money.formatMinor(stated),
    (null, final derived?) => l10n.bankPreviewOpeningDerived(
      money.formatMinor(derived),
    ),
    _ => l10n.bankPreviewNotStated,
  };
  return [
    _Fact(
      label: l10n.bankPreviewPeriod,
      value: l10n.bankPreviewPeriodValue(day.format(s.from), day.format(s.to)),
    ),
    _Fact(
      label: l10n.bankPreviewOpening,
      value: opening,
      valueKey: const ValueKey('bank-preview-opening'),
    ),
    _Fact(
      label: l10n.bankPreviewClosing,
      value: s.closingCents == null
          ? l10n.bankPreviewNotStated
          : money.formatMinor(s.closingCents!),
    ),
  ];
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value, this.valueKey});

  final String label;
  final String value;
  final Key? valueKey;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
    child: Wrap(
      spacing: AppSpacing.sm,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelLarge),
        Text(value, key: valueKey),
      ],
    ),
  );
}

class _PreviewLine extends StatelessWidget {
  const _PreviewLine({required this.line});

  final BankPreviewLine line;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final l = line.line;
    final money = appFormatOf(context).moneyIn(l.currency);
    final day = appFormatOf(context).dates(DateShape.date);
    final proposal = switch (line.proposal) {
      final p? => l10n.bankPreviewProposed(
        p.invoice.number,
        p.invoice.memberName,
      ),
      null => l10n.bankPreviewNoProposal,
    };
    final who = l.counterpartyName.isNotEmpty
        ? l.counterpartyName
        : l.remittance;
    return ListTile(
      key: ValueKey('bank-preview-line-${l.position}'),
      contentPadding: EdgeInsets.zero,
      title: Text(who, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [
          day.format(l.bookingDate),
          if (l.kind case final k?) bankLineKindLabel(l10n, k),
          if (line.alreadyImported)
            l10n.bankPreviewAlreadyImported
          else if (l.amountCents > 0)
            proposal,
        ].join(' · '),
      ),
      trailing: Text(money.formatMinor(l.amountCents)),
    );
  }
}
