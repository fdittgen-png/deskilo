// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A supplier and a member or billing customer of the same business who are one person, read from both
// sides: on the supplier's record who it also is, on the member's and the customer's record which supplier they also
// are. Those who manage purchases and billing customers both link and unlink from either side. The link moves no money:
// what the business owes the supplier and what the person owes it stay two figures, never added or subtracted.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/privacy/recording_privacy.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/text/collation.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/billing_customer.dart';
import '../../domain/supplier_balance.dart';
import '../../domain/supplier_party_link.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/money_providers.dart' show memberLabelsProvider;
import '../../providers/supplier_balance_provider.dart';
import '../../providers/supplier_providers.dart';
import '../screens/money_view_data.dart';
import '../was_member_text.dart';

/// On a supplier's record: the members and billing customers the supplier also is, or, for who may link, the question
/// whether it is one.
class SupplierPartyMemberCard extends ConsumerWidget {
  const SupplierPartyMemberCard({
    super.key,
    required this.workspaceId,
    required this.supplier,
    required this.mayLink,
    this.mayReadCustomers = false,
  });

  final String workspaceId;
  final Supplier supplier;

  /// The reader manages purchases and billing customers: they link and unlink.
  final bool mayLink;

  /// The reader reads the billing customers: without, none is asked for, named or offered.
  final bool mayReadCustomers;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final links = ref.watch(supplierPartyMembersProvider(workspaceId)).value;
    final names = ref.watch(memberLabelsProvider);
    // the one-time customers too: a link may name one, though none is offered
    final customers = !mayReadCustomers
        ? const <BillingParty>[]
        : partiesForForm(ref.watch(billingCustomersWithOneTimeProvider(workspaceId)), filming: ref.watch(recordingPrivacyProvider)).value ?? const <BillingParty>[]; // empty-ok: an unread customer is left unnamed and not offered
    if (links == null) return const SizedBox.shrink();
    final mine = [for (final l in links) if (l.supplierId == supplier.id) l];
    final Widget tile;
    if (mine.isNotEmpty) {
      final lines = _lines(l10n, mine, names, customers);
      if (lines.isEmpty) return const SizedBox.shrink();
      tile = ListTile(
        key: const ValueKey('supplier-party-member'),
        leading: const Icon(Icons.person_outline),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [for (final line in lines) Text(line)],
        ),
        subtitle: _wordsOverAction(
          Text(l10n.supplierPartyNoNetting),
          mayLink ? _unlinkButton(context, ref, workspaceId, mine.first) : null,
        ),
      );
    } else if (mayLink) {
      tile = ListTile(
        key: const ValueKey('supplier-party-none'),
        leading: const Icon(Icons.person_add_alt_outlined),
        title: Text(l10n.supplierPartyQuestion),
        subtitle: _wordsOverAction(
          Text(l10n.supplierPartyNoNetting),
          TextButton(
            key: const ValueKey('supplier-party-link'),
            onPressed: () => _pick(context, ref, names, customers),
            child: Text(l10n.supplierPartyLink),
          ),
        ),
      );
    } else {
      return const SizedBox.shrink();
    }
    return Card(margin: EdgeInsets.zero, child: tile);
  }

  /// Who the supplier also is, a line for each of its links [mine]: a customer under its billed name, a member under
  /// their own, a person who left in words. One the reader cannot name gets no line.
  List<String> _lines(
    AppLocalizations l10n,
    List<SupplierPartyMember> mine,
    Map<String, String> names,
    List<BillingParty> customers,
  ) {
    String? line(SupplierPartyMember link) {
      final id = link.memberId;
      if (id == null) return l10n.supplierPartyNoMember;
      final customer = customers.where((c) => c.subjectId == id && c.isCustomer).firstOrNull;
      if (customer != null) return l10n.supplierPartyIsCustomer(customer.displayName);
      final name = names[id] ?? '';
      return name.isEmpty ? null : l10n.supplierPartyIsMember(name);
    }

    return [for (final link in mine) ?line(link)];
  }

  /// The members and billing customers to choose from, those of the supplier's name or contact first.
  Future<void> _pick(
    BuildContext context,
    WidgetRef ref,
    Map<String, String> names,
    List<BillingParty> customers,
  ) async {
    final l10n = context.l10n;
    // a member who chose a billing identity is in both lists: they stay a member, once
    final billed = {
      for (final c in customers)
        if (c.isCustomer && !c.archived && !c.oneTime) c.subjectId: c.displayName,
    };
    final were = {for (final c in customers) c.subjectId: wasMemberText(context, c.wasMember)};
    final picked = await _pickParty(
      context,
      title: l10n.supplierPartyPickTitle,
      keyPrefix: 'supplier-party-pick',
      choices: [
        for (final MapEntry(key: id, value: name) in {...names, ...billed}.entries)
          if (name.trim().isNotEmpty)
            (
              id: id,
              name: name,
              note: were[id] ?? (billed.containsKey(id) ? l10n.supplierPartyCustomerTag : null),
              suggestion: _sameName(name, [supplier.name, supplier.contact]) ? l10n.supplierPartySuggested : null,
            ),
      ],
    );
    if (picked == null || !context.mounted) return;
    await _changeLink(
      context,
      workspaceId,
      () => ref.read(supplierCommandProvider).linkToMember(supplier.id, picked),
    );
  }
}

/// On a member's or a billing customer's record: the suppliers they also are, each opening over the record. It is
/// drawn only for who may open a supplier; anyone else sees nothing, and nothing is read for them.
///
/// With [customer], on a billing customer's record, it also says what the business owes each supplier, a line per
/// currency, and lets who may link do so there.
class SupplierRoleTile extends ConsumerWidget {
  const SupplierRoleTile({super.key, required this.workspaceId, required this.memberId, this.customer});

  final String workspaceId;
  final String memberId;

  /// The billing customer whose record this is; null on a member's record.
  final BillingParty? customer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gates = MoneyViewData.gates(ref);
    // before any read, so that no refused request is made either
    if (!gates.supplierRecordOn) return const SizedBox.shrink();
    final l10n = context.l10n;
    final links = ref.watch(supplierPartyMembersProvider(workspaceId)).value;
    final suppliers = ref.watch(suppliersProvider(workspaceId)).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value;
    // a failed read draws no role line
    if (links == null || suppliers == null) return const SizedBox.shrink();
    final party = customer;
    final mayLink = party != null && _mayLink(ref, gates.mayLinkSuppliers);
    final mine = {for (final l in links) if (l.memberId == memberId) l.supplierId: l};
    final roles = [for (final s in suppliers) if (mine.containsKey(s.id)) s];
    if (roles.isEmpty) {
      // a supplier that is someone already is unlinked on its own record first
      final taken = {for (final l in links) l.supplierId};
      final free = [for (final s in suppliers) if (s.isActive && !taken.contains(s.id)) s];
      if (!mayLink || party.archived || free.isEmpty) return const SizedBox.shrink();
      return ListTile(
        key: const ValueKey('customer-supplier-none'),
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.local_shipping_outlined),
        title: Text(l10n.customerSupplierQuestion),
        subtitle: _wordsOverAction(
          Text(l10n.supplierPartyNoNetting),
          TextButton(
            key: const ValueKey('customer-supplier-link'),
            onPressed: () => _pick(context, ref, party, free),
            child: Text(l10n.customerSupplierLink),
          ),
        ),
      );
    }
    return Column(
      children: [
        for (final supplier in roles)
          ListTile(
            key: ValueKey('member-role-supplier-${supplier.id}'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.local_shipping_outlined),
            title: Text(l10n.memberRoleSupplier(_shownName(ref, supplier))),
            subtitle: _wordsOverAction(
              party != null && gates.purchasesOn
                  ? _OwedToSupplier(workspaceId: workspaceId, supplierId: supplier.id)
                  : null,
              mayLink ? _unlinkButton(context, ref, workspaceId, mine[supplier.id]!) : null,
            ),
            trailing: const Icon(Icons.chevron_right),
            // over the record: a customer's has no address to come back to
            onTap: () => openRecordOver(context, '${Routes.moneySuppliers}/${Uri.encodeComponent(supplier.id)}'),
          ),
      ],
    );
  }

  /// Whether a supplier may be chosen or let go here by someone who [holdsRight]: the choice lists real names, so it
  /// waits until filming is over.
  bool _mayLink(WidgetRef ref, bool holdsRight) => holdsRight && !ref.watch(recordingPrivacyProvider);

  /// What [supplier] is called here: while filming, the invented name of the person whose record this is.
  String _shownName(WidgetRef ref, Supplier supplier) =>
      ref.watch(recordingPrivacyProvider) ? recordingName(memberId, supplier.name) : supplier.name;

  /// The suppliers in [free] to choose from, those of the customer's name first.
  Future<void> _pick(BuildContext context, WidgetRef ref, BillingParty party, List<Supplier> free) async {
    final l10n = context.l10n;
    final person = '${party.draft.firstName} ${party.draft.lastName}';
    final picked = await _pickParty(
      context,
      title: l10n.customerSupplierPickTitle,
      keyPrefix: 'customer-supplier-pick',
      choices: [
        for (final s in free)
          (
            id: s.id,
            name: s.name,
            note: null,
            suggestion: _sameName(party.displayName, [s.name, s.contact]) || _sameName(person, [s.name, s.contact])
                ? l10n.customerSupplierSuggested
                : null,
          ),
      ],
    );
    if (picked == null || !context.mounted) return;
    await _changeLink(
      context,
      workspaceId,
      () => ref.read(supplierCommandProvider).linkToMember(picked, party.subjectId),
    );
  }
}

/// What the business owes one supplier, a line per currency and never one sum; a balance that could not be read says so
/// with Try again, and is no zero.
class _OwedToSupplier extends ConsumerWidget {
  const _OwedToSupplier({required this.workspaceId, required this.supplierId});

  final String workspaceId;
  final String supplierId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final read = ref.watch(supplierBalancesProvider(workspaceId));
    if (read.hasError) {
      return ReadFailureBanner(
        error: read.error!,
        onRetry: () => ref.invalidate(supplierBalancesProvider(workspaceId)),
      );
    }
    final format = appFormatOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final b in read.value ?? const <SupplierBalance>[]) // empty-ok: no amount is shown while it is read
          if (b.supplierId == supplierId && b.remainingCents != 0)
            Text(l10n.customerSupplierOwed(format.moneyIn(b.currency).formatMinor(b.remainingCents))),
      ],
    );
  }
}

/// A row of the choice of whom to link: its [id] and [name], a [note] on what it is, and the [suggestion] that puts it
/// first.
typedef _PartyChoice = ({String id, String name, String? note, String? suggestion});

/// Asks which of [choices] is meant, the suggested ones first, then by name. A suggestion is computed for this question
/// and never stored; the person's tap is what links. Answers the chosen id, or null.
Future<String?> _pickParty(
  BuildContext context, {
  required String title,
  required String keyPrefix,
  required List<_PartyChoice> choices,
}) {
  final rows = [...choices]
    ..sort((a, b) {
      final bySuggestion = (b.suggestion == null ? 0 : 1) - (a.suggestion == null ? 0 : 1);
      return bySuggestion != 0 ? bySuggestion : compareNames(a.name, b.name);
    });
  return showAppDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(title),
      children: [
        for (final row in rows)
          ListTile(
            key: ValueKey('$keyPrefix-${row.id}'),
            title: Text(row.name),
            subtitle: switch ([?row.note, ?row.suggestion]) {
              [] => null,
              final words => Text(words.join(' · ')),
            },
            onTap: () => Navigator.of(context).pop(row.id),
          ),
      ],
    ),
  );
}

/// Whether [name] is one of [others], whatever the case. A name or a contact that is an e-mail address never counts: an
/// address says how to reach someone, not who they are.
bool _sameName(String name, List<String> others) {
  final n = name.trim().toLowerCase();
  return n.isNotEmpty && !n.contains('@') && others.any((o) => o.trim().toLowerCase() == n);
}

/// The second part of a tile: its [words], and under them the [action] it offers; null when there is neither. The button
/// is not put at the tile's end: in the narrow panel beside a table a long label takes the whole width there and leaves
/// none for the words.
Widget? _wordsOverAction(Widget? words, Widget? action) => words == null && action == null
    ? null
    : Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [?words, ?action]);

/// The button that ends [link], over the link the person sees.
Widget _unlinkButton(BuildContext context, WidgetRef ref, String workspaceId, SupplierPartyMember link) => TextButton(
  key: const ValueKey('supplier-party-unlink'),
  onPressed: () => _changeLink(
    context,
    workspaceId,
    () => ref.read(supplierCommandProvider).unlinkMember(link.supplierId, link.personId),
  ),
  child: Text(context.l10n.supplierPartyUnlink),
);

/// Runs the link or unlink [act] and reads the links of [workspaceId] again, also after a refusal, which is said in
/// words.
Future<void> _changeLink(BuildContext context, String workspaceId, Future<void> Function() act) async {
  final l10n = context.l10n;
  // the record may close while the answer is on its way (another workspace, Back): the page under it reads the links too
  final container = ProviderScope.containerOf(context, listen: false);
  try {
    await act();
    container.invalidate(supplierPartyMembersProvider(workspaceId));
  } on Object catch (e, st) {
    TraceLogger.instance.log(TraceLevel.warn, 'money', 'supplier link refused', error: e, stackTrace: st);
    container.invalidate(supplierPartyMembersProvider(workspaceId));
    if (!context.mounted) return;
    AppSnack.error(context, _problemText(l10n, supplierPartyLinkProblemOf(refusalCodeOf(e).code)));
  }
}

String _problemText(AppLocalizations l10n, SupplierPartyLinkProblem? problem) => switch (problem) {
  SupplierPartyLinkProblem.notAllowed => l10n.supplierPartyNotAllowed,
  SupplierPartyLinkProblem.gone => l10n.supplierPartyGone,
  SupplierPartyLinkProblem.changed => l10n.supplierPartyChanged,
  null => l10n.supplierPartyFailed,
};
