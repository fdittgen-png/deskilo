// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/saved_as_seen.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/from_file_page.dart';
import '../../../../core/parties/roles_left_seam.dart';
import '../../../../core/privacy/recording_banner.dart' show refusedWhileRecording;
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/text/collation.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../../../core/ui/from_file_button.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/business_link.dart' show NewLinkedRecordKind;
import '../../domain/purchase.dart';
import '../../domain/supplier_standing.dart';
import '../../providers/purchase_providers.dart';
import '../../providers/supplier_providers.dart';
import '../invoice_actions.dart' show workspaceTaxReference;
import '../screens/money_view_data.dart';
import 'new_from_code.dart';
import 'new_supplier.dart' show NewSupplierFlow, suppliersToCompare;
import 'supplier_balance_line.dart';
import 'supplier_bank_dialog.dart';
import 'supplier_contacts_dialog.dart';
import 'supplier_dialogs.dart';

/// #2567 — opens the suppliers of [workspaceId]. The caller decides when to
/// offer it; the server decides who may write. [lookupOn] offers Find by VAT
/// number in the form (the `viesVerification` flag).
Future<void> showSuppliersSheet(
  BuildContext context,
  String workspaceId, {
  bool lookupOn = false,
}) => showAppSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (_) => SuppliersView(workspaceId: workspaceId, lookupOn: lookupOn),
);

/// The supplier list with what waits for review, add, edit, archive and the
/// bank-detail door.
class SuppliersView extends ConsumerWidget {
  const SuppliersView({
    required this.workspaceId,
    this.lookupOn = false,
    this.embedded = false,
    this.query = '',
    this.onOpenPayables,
    super.key,
  });

  final String workspaceId;

  /// #3070 — on a screen of its own, not in a sheet: a plain list.
  final bool embedded;

  /// #3070 — what the list is narrowed to: a name, a number or a tax id.
  final String query;

  /// Available only where the caller can read workspace-wide payables.
  final void Function(String supplierId)? onOpenPayables;

  /// Whether the form may ask a company registry (#2863).
  final bool lookupOn;

  void _refresh(WidgetRef ref) {
    ref
      ..invalidate(suppliersProvider(workspaceId))
      ..invalidate(supplierReviewsProvider(workspaceId));
  }

  /// Adds a supplier ([supplier] null) or edits one.
  Future<void> edit(
    BuildContext context,
    WidgetRef ref,
    Supplier? supplier,
  ) async {
    // the form of a supplier would save the invented one over the true one: it does not open while filming
    if (supplier != null && refusedWhileRecording(context, ref)) return;
    final reference = workspaceTaxReference(ref);
    if (reference == null) {
      AppSnack.error(context, context.l10n.workspaceTaxContextNotReady);
      return;
    }
    final command = ref.read(supplierCommandProvider);
    // compared with what is typed, never shown as a list: the true suppliers, filmed or not
    final compared = await suppliersToCompare(ref, workspaceId);
    if (!context.mounted) return;
    final byCode = NewByCode(ref, workspaceId: workspaceId, kind: NewLinkedRecordKind.supplier);
    final result = await showSupplierDialog(
      context,
      supplier,
      reference: reference,
      business: (
        country: MoneyViewData.homeCountry(ref),
        lookupWorkspaceId: lookupOn ? workspaceId : null,
        byCode: byCode.ask,
      ),
      compared: compared,
      onSave: (draft) async {
        try {
          return await command.save(workspaceId, draft);
        } on ValuesChangedMeanwhile {
          // the list behind the form shows what is stored now
          if (context.mounted) _refresh(ref);
          rethrow;
        }
      },
    );
    if (result == null || !context.mounted) return;
    switch (result) {
      // The lookup or the form met a supplier already there: edit that
      // one, create none.
      case SupplierDialogOpenExisting(:final supplier):
        return edit(context, ref, supplier);
      // somebody here in another role: the form for that person, and then their record
      case final SupplierDialogForPerson taken:
        final id = await NewSupplierFlow(ref, workspaceId: workspaceId).goOn(context, taken);
        if (id == null || !context.mounted) return;
        _refresh(ref);
        await _openSaved(context, ref, id);
      // its record says that the link waits for the business
      case SupplierDialogLinked(:final record):
        _refresh(ref);
        byCode.tell(context, record);
        if (onOpenPayables case final open?) {
          open(record.recordId);
        } else {
          await _openSaved(context, ref, record.recordId);
        }
      case SupplierDialogSaved(:final id):
        _refresh(ref);
        final l10n = context.l10n;
        AppSnack.success(
          context,
          l10n.suppliersSaved,
          action: SnackBarAction(
            key: const ValueKey('supplier-saved-open'),
            label: l10n.suppliersSavedOpen,
            onPressed: () => unawaited(_openSaved(context, ref, id)),
          ),
        );
    }
  }

  /// Back to the supplier just saved, from the success notice.
  Future<void> _openSaved(
    BuildContext context,
    WidgetRef ref,
    String id,
  ) async {
    final suppliers = await ref.read(suppliersProvider(workspaceId).future);
    if (!context.mounted) return;
    for (final s in suppliers) {
      if (s.id == id) return edit(context, ref, s);
    }
  }

  /// The other roles of the person the supplier [s] is linked to; null for a supplier who is nobody here. Without an
  /// answer to who it is, the task says that it does not know them all.
  Future<RolesLeft?> _rolesOf(BuildContext context, WidgetRef ref, Supplier s) async {
    final of = ref.read(rolesLeftProvider);
    if (of == null) return null;
    String? person;
    try {
      final links = await ref.read(supplierPartyMembersProvider(workspaceId).future);
      person = links.where((l) => l.supplierId == s.id).firstOrNull?.memberId;
      if (person == null) return null;
    } on Object catch (e, st) {
      TraceLogger.instance.log(TraceLevel.warn, 'money', 'person of a supplier not read', error: e, stackTrace: st);
    }
    if (!context.mounted) return null;
    return of(
      context,
      holder: (workspaceId: workspaceId, personId: person, name: s.name),
      ending: PersonRole.supplier,
      recordId: s.id,
    );
  }

  /// Archives [s], or restores it when archived. One who is a person here is archived after asking, with what stays.
  Future<void> archive(BuildContext context, WidgetRef ref, Supplier s) async {
    final left = s.isActive ? await _rolesOf(context, ref, s) : null;
    if (left != null && !await left.ask()) return;
    if (!context.mounted) return;
    final command = ref.read(supplierCommandProvider);
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'supplier archive failed',
      errorText: context.l10n.suppliersRefused,
      action: () => s.isActive ? command.archive(s.id) : command.restore(s.id),
    );
    if (!ok) return;
    _refresh(ref);
    await left?.endTicked();
  }

  /// #4518 -- whether the suppliers' contacts are on, and their door shown.
  bool contactsOn(WidgetRef ref) => MoneyViewData.gates(ref).supplierContactsOn;

  /// Opens [s]'s contacts and the terms agreed with it.
  Future<void> contacts(BuildContext context, Supplier s) => showSupplierContactsDialog(context, workspaceId, s);

  /// Changes [s]'s bank account: #5234 -- the save runs inside the editor,
  /// which stays open with what was typed when it is refused.
  Future<void> bank(BuildContext context, WidgetRef ref, Supplier s) async {
    final revision = await showSupplierBankDialog(context, workspaceId, s);
    if (revision == null || !context.mounted) return;
    _refresh(ref);
    AppSnack.success(context, context.l10n.suppliersBankSaved(revision.toString()));
  }

  Future<void> _resolve(
    BuildContext context,
    WidgetRef ref,
    SupplierReview review,
    String? supplierId,
  ) async {
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'supplier review failed',
      errorText: context.l10n.suppliersRefused,
      action: () => ref
          .read(supplierCommandProvider)
          .resolveReview(review.id, supplierId),
    );
    if (!ok || !context.mounted) return;
    _refresh(ref);
    AppSnack.success(context, context.l10n.suppliersReviewDone);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final allRead = ref.watch(suppliersProvider(workspaceId)).shownRead(keep: ref.watch(keepsShownPeopleProvider));
    // #3680 — the list as read, or its failure: never "no supplier".
    final standIn = ReadsAnswer.of([allRead]).standIn(
      onRetry: () => ref.invalidate(suppliersProvider(workspaceId)),
    );
    if (standIn != null) return standIn;
    final all = allRead.requireValue;
    final needle = foldForSearch(query.trim());
    final suppliers = needle.isEmpty
        ? all
        : [
            for (final s in all)
              if (foldForSearch('${s.number} ${s.name} ${s.taxIdEntered}').contains(needle))
                s,
          ];
    // #3070 — what each supplier cost this year; a failed or empty read
    // simply leaves the line out.
    final standings = supplierStandings(
      ref.watch(purchasesProvider(workspaceId)).value ??
          const <PurchaseSummary>[],
      year: ref.watch(clockProvider).now().year,
    );
    final reviews =
        ref.watch(supplierReviewsProvider(workspaceId)).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value ??
        const <SupplierReview>[];
    final children = <Widget>[
        const SizedBox(height: AppSpacing.sm),
        Text(
          l10n.suppliersIntro,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        FilledButton.icon(
          key: const ValueKey('supplier-add'),
          onPressed: () => edit(context, ref, null),
          icon: const Icon(Icons.add),
          label: Text(l10n.suppliersAdd),
        ),
        if (reviews.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          Text(l10n.suppliersReviewTitle, style: theme.textTheme.titleSmall),
          for (final r in reviews)
            _ReviewTile(
              review: r,
              suppliers: suppliers,
              onResolve: (id) => _resolve(context, ref, r, id),
            ),
        ],
        const SizedBox(height: AppSpacing.lg),
        if (suppliers.isEmpty) Text(l10n.suppliersEmpty),
        // not in the sheet, which a form opens: the page would lie under it
        if (embedded && all.isEmpty) const FromFileButton(FromFile.suppliers),
        for (final s in suppliers)
          ListTile(
            key: ValueKey('supplier-${s.id}'),
            contentPadding: EdgeInsets.zero,
            title: Text(
              s.isActive
                  ? '${s.number} · ${s.name}'
                  : l10n.valueInParens(
                      '${s.number} · ${s.name}',
                      l10n.suppliersArchivedTag,
                    ),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text([
                _taxLine(l10n, s),
                if (standings[s.id] case final st?
                    when st.lastBillOn != null)
                  l10n.suppliersStanding(
                    appFormatOf(context).date(st.lastBillOn!),
                    appFormatOf(context).moneyIn(st.currency).formatMinor(st.yearGrossCents),
                  ),
                ].join('\n')),
                if (onOpenPayables case final open?)
                  SupplierBalanceLine(
                    key: ValueKey('supplier-balance-${s.id}'),
                    workspaceId: workspaceId,
                    supplierId: s.id,
                    onOpenPayables: () => open(s.id),
                  ),
              ],
            ),
            trailing: Wrap(
              children: [
                IconButton(
                  key: ValueKey('supplier-edit-${s.id}'),
                  tooltip: l10n.suppliersEdit,
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => edit(context, ref, s),
                ),
                if (contactsOn(ref))
                  IconButton(
                    key: ValueKey('supplier-contacts-${s.id}'),
                    tooltip: l10n.suppliersContacts,
                    icon: const Icon(Icons.contacts_outlined),
                    onPressed: () => contacts(context, s),
                  ),
                IconButton(
                  key: ValueKey('supplier-bank-${s.id}'),
                  tooltip: l10n.suppliersBank,
                  icon: const Icon(Icons.account_balance_outlined),
                  onPressed: () => bank(context, ref, s),
                ),
                IconButton(
                  key: ValueKey('supplier-archive-${s.id}'),
                  tooltip: s.isActive
                      ? l10n.suppliersArchive
                      : l10n.suppliersRestore,
                  icon: Icon(
                    s.isActive
                        ? Icons.archive_outlined
                        : Icons.unarchive_outlined,
                  ),
                  onPressed: () => archive(context, ref, s),
                ),
              ],
            ),
          ),
    ];
    return embedded
        ? ListView(
            key: const ValueKey('suppliers-list'),
            padding: AppSpacing.mdAll,
            children: children,
          )
        : SheetShell(title: l10n.bookRoleSuppliers, children: children);
  }

  static String _taxLine(AppLocalizations l10n, Supplier s) {
    if (s.taxIdEntered.isEmpty) return l10n.suppliersTaxUnverified;
    final tag = s.isVerified
        ? l10n.suppliersTaxVerified
        : l10n.suppliersTaxUnverified;
    return '${s.taxIdEntered} · $tag';
  }
}

class _ReviewTile extends StatelessWidget {
  const _ReviewTile({
    required this.review,
    required this.suppliers,
    required this.onResolve,
  });

  final SupplierReview review;
  final List<Supplier> suppliers;
  final void Function(String? supplierId) onResolve;

  String _text(AppLocalizations l10n) => switch (review.reason) {
    SupplierReviewReason.missingIdentifier => l10n.suppliersReviewMissing(
      review.sourceName,
    ),
    SupplierReviewReason.unverifiedIdentifier => l10n.suppliersReviewUnverified(
      review.sourceName,
      review.sourceIdentifier,
    ),
    SupplierReviewReason.groupIdentifier => l10n.suppliersReviewGroup(
      review.sourceName,
      review.sourceIdentifier,
    ),
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final candidates = [
      for (final s in suppliers)
        if (review.candidateIds.contains(s.id)) s,
    ];
    return Padding(
      key: ValueKey('supplier-review-${review.id}'),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_text(l10n)),
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              for (final c in candidates)
                TextButton(
                  key: ValueKey('supplier-review-link-${c.id}'),
                  onPressed: () => onResolve(c.id),
                  child: Text(l10n.suppliersReviewLinkTo(c.name)),
                ),
              TextButton(
                key: ValueKey('supplier-review-new-${review.id}'),
                onPressed: () => onResolve(null),
                child: Text(l10n.suppliersReviewNew),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
