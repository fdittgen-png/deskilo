// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5234 -- a supplier's bank details: the revisions as read (loading, failed
// with Try again, or none recorded -- never "none" for a read that failed), and
// the next revision. The save runs inside the form: a refused save keeps what
// was typed and says why. Removing the details is its own switch with what it
// does said before the save; an empty IBAN is never read as "remove".
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/fact_line.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/private_values.dart' show privateValueMask;
import '../../../../core/text/text_limits.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../l10n/app_localizations.dart';
import '../../providers/supplier_providers.dart';

/// The form's fields: its controllers' keys and the keys of their problems.
const _holder = 'holder', _iban = 'iban', _bic = 'bic';

/// The bank-detail revisions of [supplier] and the form for the next one: the
/// revision the server recorded, or null when cancelled.
Future<int?> showSupplierBankDialog(
  BuildContext context,
  String workspaceId,
  Supplier supplier,
) async {
  final l10n = context.l10n;
  final save = MaterialLocalizations.of(context).saveButtonLabel;
  final key = (workspaceId: workspaceId, supplierId: supplier.id);
  final fields = FormControllers();
  var clearing = false;
  int? saved;
  final done = await showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: '${l10n.suppliersBank} · ${supplier.name}',
      submitLabel: save,
      submitKey: const ValueKey('supplier-bank-save'),
      onDispose: fields.dispose,
      // a blank IBAN is a mistake, not a removal: removing is the switch
      validate: () => !clearing && fields.text(_iban).isEmpty
          ? {_iban: l10n.suppliersBankIbanNeeded}
          : const {},
      onSubmit: () => guardSave(
        domain: 'money',
        message: 'supplier bank change failed',
        problem: (_) => l10n.suppliersBankRefused,
        action: () async {
          saved = await ref
              .read(supplierCommandProvider)
              .changeBank(
                supplier.id,
                accountHolder: clearing ? '' : fields.text(_holder),
                iban: clearing ? '' : fields.text(_iban),
                bic: clearing ? '' : fields.text(_bic),
              );
          ref.invalidate(supplierBankHistoryProvider(key));
        },
      ),
      builder: (context, refresh) => [
        _BankHistory(id: key),
        const FormGap(),
        AppSwitchRow(
          key: const ValueKey('supplier-bank-clear'),
          title: l10n.suppliersBankClear,
          value: clearing,
          onChanged: (v) {
            clearing = v;
            refresh();
          },
        ),
        const FormGap(),
        if (clearing)
          InlineBanner(
            key: const ValueKey('supplier-bank-clear-preview'),
            icon: Icons.warning_amber_outlined,
            text: l10n.suppliersBankClearPreview,
          )
        else ...[
          AppTextField(
            key: const ValueKey('supplier-bank-holder'),
            controller: fields[_holder],
            fieldKey: _holder,
            label: l10n.suppliersBankHolder,
            maxLength: TextLimits.bankAccountHolder,
            autofillHints: const [AutofillHints.name],
          ),
          const FormGap(),
          AppTextField(
            key: const ValueKey('supplier-bank-iban'),
            controller: fields[_iban],
            fieldKey: _iban,
            label: l10n.suppliersBankIban,
            maxLength: TextLimits.bankIban,
            autocorrect: false,
            textCapitalization: TextCapitalization.characters,
          ),
          const FormGap(),
          AppTextField(
            key: const ValueKey('supplier-bank-bic'),
            controller: fields[_bic],
            fieldKey: _bic,
            label: l10n.suppliersBankBic,
            maxLength: TextLimits.bankBic,
            autocorrect: false,
            textCapitalization: TextCapitalization.characters,
          ),
        ],
      ],
    ),
  );
  return done ? saved : null;
}

/// The revisions as read: the progress, the failure with Try again (the typed
/// fields stay as they are), "none recorded" only for an answer with none.
class _BankHistory extends ConsumerWidget {
  const _BankHistory({required this.id});

  final ({String workspaceId, String supplierId}) id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final read = supplierBankHistoryProvider(id);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.suppliersBankHistory, style: Theme.of(context).textTheme.titleSmall),
        AsyncReadBody<List<SupplierBankRevision>>.part(
          value: ref.watch(read),
          onRetry: () => ref.invalidate(read),
          refusal: (_) => l10n.suppliersBankHistoryUnavailable,
          retryKey: const ValueKey('supplier-bank-history-retry'),
          isEmpty: (history) => history.isEmpty,
          data: (history) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (history.isEmpty) Text(l10n.suppliersBankNone, key: const ValueKey('supplier-bank-none')),
              for (final r in history)
                Text(
                  key: ValueKey('supplier-bank-rev-${r.revision}'),
                  factLine(l10n, [
                    l10n.suppliersBankRevision(r.revision.toString(), _outcome(l10n, r.validation)),
                    _masked(r.iban),
                  ]),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

String _outcome(AppLocalizations l10n, BankValidation v) => switch (v) {
  BankValidation.valid => l10n.suppliersBankValid,
  BankValidation.invalid => l10n.suppliersBankInvalid,
  BankValidation.cleared => l10n.suppliersBankCleared,
};

/// An account as the history shows it: its last four characters, the rest masked.
String _masked(String iban) =>
    iban.length <= 4 ? iban : '$privateValueMask ${iban.substring(iban.length - 4)}';
