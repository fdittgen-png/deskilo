// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The VAT numbers a customer has in other countries, in its record: each with its country and its last check. Whoever manages the
// customers adds and removes them, whoever issues invoices has one checked, everybody else who sees the record reads them.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/country_names.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_privacy.dart' show recordingRegistration;
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/billing_customer.dart';
import '../../domain/customer_vat_number.dart';
import '../../domain/vies_check.dart';
import '../../providers/customer_contact_providers.dart' show CustomerKey;
import '../../providers/customer_vat_number_providers.dart';
import '../../providers/vies_providers.dart';
import '../screens/money_view_data.dart';
import 'customer_vat_number_sheet.dart';
import 'member_billing_tiles.dart' show ViesCheckTile;

/// Whether the record of [customer] shows its VAT numbers in other countries: a business with a billing record, or a record that
/// does not say what it is and names a company or a VAT number. A customer met once has its one order only.
bool showsVatNumbersOf(BillingParty customer) =>
    customer.keepsRecord &&
    !customer.oneTime &&
    switch (customer.capacity) {
      'business' => true,
      null => customer.draft.company.isNotEmpty || customer.draft.vatId.isNotEmpty,
      _ => false,
    };

/// [vatId] as it is shown: an invented one while [recording].
String shownVatId(String vatId, {required bool recording}) =>
    recording ? recordingRegistration(vatId, vatId: vatId, legalId: '').vatId : vatId;

/// The further VAT numbers of [customer]; with [canManage] and the server's word the doors to add and remove them.
class CustomerVatNumbersSection extends ConsumerWidget {
  const CustomerVatNumbersSection({required this.customer, required this.canManage, super.key});

  final CustomerKey customer;
  final bool canManage;

  /// Has [number] checked. A service that does not answer is an answer too: the entry then says so.
  Future<void> _check(BuildContext context, WidgetRef ref, CustomerVatNumber number) async {
    final saved = SavedTables(ref, const ['customer_vat_numbers']);
    final asked = await runGuarded(
      context,
      domain: 'money',
      message: 'vies check failed',
      errorText: context.l10n.viesCheckFailed,
      action: () => ref.read(checkViesProvider)(customer.workspaceId, customer.subjectId, numberId: number.id),
    );
    if (asked) await saved.readAgain();
  }

  /// Asks once whether [number], [shown] to the person, goes, and removes it.
  Future<void> _remove(BuildContext context, WidgetRef ref, CustomerVatNumber number, String shown) async {
    final l10n = context.l10n;
    final saved = SavedTables(ref, const ['customer_vat_numbers']);
    final commands = ref.read(customerVatNumberCommandsProvider);
    final agreed = await showAppDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(l10n.customerVatNumberRemoveTitle(shown)),
        content: Text(l10n.customerVatNumberRemoveText, key: const ValueKey('customer-vat-number-remove-text')),
        actions: [
          TextButton(
            key: const ValueKey('customer-vat-number-remove-cancel'),
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
          ),
          FilledButton(
            key: const ValueKey('customer-vat-number-remove-confirm'),
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(l10n.customerVatNumberRemove),
          ),
        ],
      ),
    );
    if (agreed != true || !context.mounted) return;
    final removed = await runGuarded(
      context,
      domain: 'money',
      message: 'removing a VAT number failed',
      errorText: l10n.customerVatNumberRemoveFailed,
      action: () => commands.remove(customer.workspaceId, customer.subjectId, number.id),
    );
    if (removed) await saved.readAgain();
  }

  /// One number with its country and its check; what the person may do stands under it.
  Widget _entry(BuildContext context, WidgetRef ref, CustomerVatNumber number, {required bool may}) {
    final l10n = context.l10n;
    final shown = shownVatId(number.vatId, recording: ref.watch(recordingPrivacyProvider));
    final maySend = MoneyViewData.mayIssueInvoices(ref) && MoneyViewData.gates(ref).supplierLookupOn;
    return Column(
      key: ValueKey('customer-vat-number-${number.id}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(number.check.status == ViesStatus.valid ? Icons.verified_outlined : Icons.fact_check_outlined),
          title: Text(shown),
          subtitle: Text(
            '${localizedCountryName(l10n, number.country)}\n${ViesCheckTile.statusText(l10n, number.check, appFormatOf(context))}',
          ),
        ),
        if (maySend || may)
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              if (maySend)
                TextButton(
                  key: ValueKey('customer-vat-number-check-${number.id}'),
                  onPressed: () => _check(context, ref, number),
                  child: Text(number.check.status == ViesStatus.none ? l10n.viesCheckNow : l10n.goodsAbroadDoCheckAgain),
                ),
              if (may)
                TextButton(
                  key: ValueKey('customer-vat-number-remove-${number.id}'),
                  onPressed: () => _remove(context, ref, number, shown),
                  child: Text(l10n.customerVatNumberRemove),
                ),
            ],
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final read = ref.watch(customerVatNumbersProvider(customer));
    final may = canManage && (read.settled?.may ?? false);
    return Column(
      key: const ValueKey('customer-vat-numbers'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormGap(),
        Text(l10n.customerVatNumbersTitle, style: Theme.of(context).textTheme.titleSmall),
        const FormGap.small(),
        AsyncReadBody<CustomerVatNumbers>.part(
          value: read,
          retryKey: const ValueKey('customer-vat-numbers-retry'),
          onRetry: () => ref.invalidate(customerVatNumbersProvider(customer)),
          data: (kept) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (kept.numbers.isEmpty) Text(l10n.customerVatNumbersNone, key: const ValueKey('customer-vat-numbers-none')),
              for (final number in kept.numbers) _entry(context, ref, number, may: may),
            ],
          ),
        ),
        if (may)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('customer-vat-number-add'),
              onPressed: () => showCustomerVatNumberSheet(context, customer),
              icon: const Icon(Icons.add),
              label: Text(l10n.customerVatNumberAdd),
            ),
          ),
      ],
    );
  }
}
