// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who a document is for: the one customer field of an invoice, a quote and an
// order. It opens the list of the billing customers, then the members, with a
// search once the list is long and "New customer" as its last row; whoever is
// chosen stands under it with address and VAT number.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/collation.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/billing_customer.dart';
import '../../domain/document_customers.dart';
import '../../providers/billing_customer_names.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/money_workspace_seam.dart';
import '../customer_name_text.dart';
import '../widgets/billing_customer_opener.dart';
import 'document_buyer.dart';

/// The number of entries from which the list is searched rather than read.
const _searchFrom = 8;

/// The customer field of a document made out to [value].
class DocumentCustomerField extends ConsumerWidget {
  const DocumentCustomerField({
    super.key,
    required this.keyPrefix,
    required this.workspaceId,
    required this.value,
    required this.hint,
    required this.onChanged,
    required this.onRecordChanged,
    this.noCustomers,
    this.locked = false,
  });

  /// The prefix of the keys: `<prefix>-customer` for the field, `<prefix>-buyer-...` for who is chosen.
  final String keyPrefix;
  final String workspaceId;

  /// The subject the document is made out to; null while nobody is chosen.
  final String? value;
  final String hint;

  /// What to say when there is nobody to choose and the person may add nobody; null leaves the empty field.
  final String? noCustomers;
  final bool locked;

  /// Called with whoever was chosen, or just added.
  final ValueChanged<String> onChanged;

  /// Called when the record of whoever is chosen was changed from here.
  final VoidCallback onRecordChanged;

  /// Opens the list and takes the answer: an entry, or a new customer from its own form.
  Future<void> _choose(
    BuildContext context,
    WidgetRef ref,
    DocumentCustomers people,
    List<BillingParty> parties, {
    required bool mayAdd,
  }) async {
    final picked = await showTask<_Pick>(
      context,
      size: TaskSize.short,
      builder: (_) => DocumentCustomerList(
        customers: people.customers,
        members: people.members,
        chosenId: people.chosen?.id,
        mayAdd: mayAdd,
      ),
    );
    if (picked == null || !context.mounted) return;
    final records = BillingCustomerFlow(ref, workspaceId: workspaceId);
    final chosen = picked.customer;
    if (chosen == null) {
      final added = await records.edit(context);
      if (added != null && context.mounted) onChanged(added);
      return;
    }
    onChanged(chosen.id);
    // a buyer without a name cannot be billed: its record opens, where the name is entered
    if (chosen.name.isEmpty) {
      final party = parties.where((p) => p.subjectId == chosen.id).firstOrNull;
      final saved = await records.openRecord(context, subjectId: chosen.id, party: party);
      if (saved && context.mounted) onRecordChanged();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final read = documentParties(ref, workspaceId);
    final parties = read.hasValue ? read.requireValue : const <BillingParty>[];
    final people = documentCustomers(ref, parties, value);
    final mayAdd = ref.watch(billingCustomersReadableProvider) && ref.watch(mayManageBillingCustomersProvider);
    final chosen = people.chosen;
    // somebody just added is named once the list has been read again
    final waiting = read.isLoading && (!read.hasValue || (chosen != null && people.chosenParty == null && chosen.name.isEmpty));
    if (noCustomers case final said? when chosen == null && read.hasValue && people.length == 0 && !mayAdd) {
      return Text(said, key: ValueKey('$keyPrefix-no-customers'));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FieldFace(
          key: ValueKey('$keyPrefix-customer'),
          label: l10n.invoicingColCustomer,
          hint: hint,
          // a name still being read is not said to be missing
          text: chosen == null || (chosen.name.isEmpty && waiting) ? null : customerNameText(l10n, chosen.name),
          onTap: locked || waiting ? null : () => unawaited(_choose(context, ref, people, parties, mayAdd: mayAdd)),
        ),
        if (waiting) const LinearProgressIndicator(),
        if (read.hasError && !read.isLoading) ...[
          const FormGap.small(),
          // the members stay on offer; the customers are said not to be read, never to be none
          ReadFailureBanner(
            error: read.error!,
            onRetry: () => ref
              ..invalidate(billingCustomersProvider(workspaceId))
              ..invalidate(billingCustomersWithOneTimeProvider(workspaceId)),
          ),
        ],
        if (chosen != null) ...[
          const FormGap.small(),
          DocumentBuyer(
            keyPrefix: keyPrefix,
            workspaceId: workspaceId,
            subjectId: chosen.id,
            locked: locked,
            // recorder-key-exempt: its own controls carry the keys of the prefix
            onChanged: onRecordChanged,
          ),
        ],
      ],
    );
  }
}

/// The closed field: a labelled box that opens the list, by tap or by keyboard.
class _FieldFace extends StatelessWidget {
  const _FieldFace({super.key, required this.label, required this.hint, required this.text, required this.onTap});

  final String label;
  final String hint;
  final String? text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onTap != null,
    child: InkWell(
      // recorder-key-exempt: the field around it carries the key
      onTap: onTap,
      child: InputDecorator(
        isEmpty: text == null,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          enabled: onTap != null,
          suffixIcon: const Icon(Icons.arrow_drop_down),
        ),
        child: text == null ? null : Text(text!, maxLines: 2, overflow: TextOverflow.ellipsis),
      ),
    ),
  );
}

/// The answer of the list: an entry, or null for "New customer".
class _Pick {
  const _Pick(this.customer);

  final DocumentCustomer? customer;
}

/// The open list: a search from [_searchFrom] entries on, the customers, the members under their own heading, and
/// "New customer" as the last row, in sight however long the list is.
class DocumentCustomerList extends StatefulWidget {
  const DocumentCustomerList({super.key, required this.customers, required this.members, required this.chosenId, required this.mayAdd});

  final List<DocumentCustomer> customers;
  final List<DocumentCustomer> members;
  final String? chosenId;
  final bool mayAdd;

  @override
  State<DocumentCustomerList> createState() => _CustomerListState();
}

class _CustomerListState extends State<DocumentCustomerList> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// The entries of [all] the search text is found in, by name or town, whatever the accents.
  List<DocumentCustomer> _found(List<DocumentCustomer> all) {
    final wanted = foldForSearch(_search.text.trim());
    if (wanted.isEmpty) return all;
    return [
      for (final c in all)
        if (foldForSearch('${c.name} ${c.town}').contains(wanted)) c,
    ];
  }

  /// One entry; its town tells two of the same name apart.
  Widget _row(BuildContext context, DocumentCustomer c) => ListTile(
    key: ValueKey('customer-pick-${c.id}'),
    title: Text(customerNameText(context.l10n, c.name)),
    subtitle: c.town.isEmpty ? null : Text(c.town),
    selected: c.id == widget.chosenId,
    onTap: () => Navigator.of(context).pop(_Pick(c)),
  );

  Widget _heading(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.xs),
    child: Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.labelLarge)),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final customers = _found(widget.customers);
    final members = _found(widget.members);
    return SafeArea(
      child: Padding(
        // the list stays above the keyboard while a name is typed
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.customers.length + widget.members.length >= _searchFrom)
              Padding(
                padding: const EdgeInsets.only(left: AppSpacing.md, top: AppSpacing.md, right: AppSpacing.md),
                child: AppTextField(
                  key: const ValueKey('customer-pick-search'),
                  controller: _search,
                  label: l10n.billingCustomersSearch,
                  onChanged: (_) {
                    // a search is no work to lose: leaving the list never asks about it
                    TaskSession.maybeOf(context)?.completed();
                    setState(() {});
                  },
                ),
              ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  if (customers.isNotEmpty) _heading(context, l10n.invoicingViewCustomers),
                  for (final c in customers) _row(context, c),
                  if (members.isNotEmpty) _heading(context, l10n.documentMembersHeading),
                  for (final c in members) _row(context, c),
                  if (customers.isEmpty && members.isEmpty)
                    Padding(padding: AppSpacing.mdAll, child: Text(l10n.documentCustomersNoneFound)),
                ],
              ),
            ),
            if (widget.mayAdd) ...[
              const Divider(height: 1),
              ListTile(
                key: const ValueKey('customer-pick-new'),
                leading: const Icon(Icons.add),
                title: Text(l10n.documentCustomerNew),
                onTap: () => Navigator.of(context).pop(const _Pick(null)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
