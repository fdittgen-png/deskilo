// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/country_names.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/app_dialog.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../core/ui/scoped_messenger.dart';
import '../../domain/workspace_readiness.dart';
import '../../providers/local_setup_providers.dart';

/// Opens the invoices issued from a site that needs a business of its own, a full page on a phone and a panel at the
/// desk, and then the invoice the reader picked.
Future<void> _openForeignSiteInvoices(BuildContext context, String workspaceId) async {
  final picked = WindowClass.of(context) == WindowClass.compact
      ? await showAppDialog<String>(
          context: context,
          builder: (_) =>
              AppDialog.fullscreen(child: ScopedMessenger(child: ForeignSiteInvoicesPage(workspaceId: workspaceId))),
        )
      : await showTask<String>(
          context,
          size: TaskSize.standard,
          builder: (_) => ScopedMessenger(child: ForeignSiteInvoicesPage(workspaceId: workspaceId)),
        );
  // The invoice opens at its own address once the list is closed: a page pushed under the list would not be seen.
  if (picked != null && context.mounted) openRecordFrom(context, '/invoices/$picked');
}

/// The button of the notice "a site needs a business of its own": how many invoices there are, and the list behind it.
/// Nothing where there is none, or where this server has no such list.
class ForeignSiteInvoicesButton extends ConsumerWidget {
  const ForeignSiteInvoicesButton({super.key, required this.workspaceId});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final total = ref.watch(foreignSiteInvoicesProvider(workspaceId)).value?.total ?? 0;
    if (total == 0) return const SizedBox.shrink();
    return TextButton(
      key: const ValueKey('foreign-site-invoices-open'),
      onPressed: () => _openForeignSiteInvoices(context, workspaceId),
      child: Text(context.l10n.foreignSiteInvoicesOpen(total)),
    );
  }
}

/// The list: what it is and who decides, then the invoices, newest first. A row answers its invoice's id.
@visibleForTesting
class ForeignSiteInvoicesPage extends ConsumerWidget {
  const ForeignSiteInvoicesPage({super.key, required this.workspaceId});

  final String workspaceId;

  /// Reads the next page; a failure is said and what was read stays.
  Future<void> _more(BuildContext context, WidgetRef ref) => runGuarded(
    context,
    domain: 'money',
    message: 'more invoices of foreign sites failed',
    errorText: context.l10n.assignPaymentReadFailedInvoices,
    action: () => ref.read(foreignSiteInvoicesProvider(workspaceId).notifier).more(),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: pageBar(context, title: l10n.foreignSiteInvoicesTitle, leading: const CloseButton()),
      body: AsyncReadBody<ForeignSiteInvoicePage?>(
        value: ref.watch(foreignSiteInvoicesProvider(workspaceId)),
        onRetry: () => ref.invalidate(foreignSiteInvoicesProvider(workspaceId)),
        retryKey: const ValueKey('foreign-site-invoices-retry'),
        data: (page) {
          final rows = page?.rows ?? const <ForeignSiteInvoice>[];
          if (rows.isEmpty) {
            return EmptyState(icon: Icons.receipt_long_outlined, title: l10n.foreignSiteInvoicesEmpty);
          }
          return ListView(
            padding: const EdgeInsets.all(AppSpacing.md),
            children: [
              Text(l10n.foreignSiteInvoicesIntro),
              const SizedBox(height: AppSpacing.sm),
              for (final row in rows) _InvoiceRow(row: row),
              if (page?.next != null)
                TextButton(
                  key: const ValueKey('foreign-site-invoices-more'),
                  onPressed: () => _more(context, ref),
                  child: Text(l10n.myReservationsLoadMore),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// One invoice: its number and amount, then the day, the site and country it was issued from, and whether it is voided.
class _InvoiceRow extends ConsumerWidget {
  const _InvoiceRow({required this.row});

  final ForeignSiteInvoice row;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = ref.watch(appFormatProvider);
    return ListTile(
      key: ValueKey('foreign-site-invoice-${row.id}'),
      contentPadding: EdgeInsets.zero,
      title: Text(row.number),
      subtitle: Text(
        [
          format.isoDay(row.day),
          if (row.site.isNotEmpty) row.site,
          localizedCountryName(l10n, row.country),
          if (row.voided) l10n.memberInvoiceVoided,
        ].join(' · '),
      ),
      trailing: Text(format.money(row.amountCents, currency: row.currency)),
      onTap: () => Navigator.of(context).pop(row.id),
    );
  }
}
