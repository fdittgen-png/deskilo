// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3855 / #4690 -- on a supplier's record: the member of the business it also is, linked as the same person, with the
// way to link or unlink it for those who manage purchases and billing customers both. The link moves no money: what
// the business owes the supplier and what the member owes stay two figures.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/providers/workspace_providers.dart' show mayManageBillingCustomersProvider, memberNamesProvider;
import '../../domain/supplier_party_link.dart';
import '../../providers/supplier_providers.dart';

class SupplierPartyMemberCard extends ConsumerWidget {
  const SupplierPartyMemberCard({
    super.key,
    required this.workspaceId,
    required this.supplier,
    required this.mayManagePurchases,
  });

  final String workspaceId;
  final Supplier supplier;

  /// The reader manages purchases; with billing customers too, they link and unlink.
  final bool mayManagePurchases;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final mayLink = mayManagePurchases && ref.watch(mayManageBillingCustomersProvider);
    final links = ref.watch(supplierPartyMembersProvider(workspaceId)).value;
    final names = ref.watch(memberNamesProvider).value ?? const <String, String>{};
    if (links == null) return const SizedBox.shrink();
    final link = links.where((l) => l.supplierId == supplier.id).firstOrNull;
    final unlink = link == null || !mayLink
        ? null
        : TextButton(
            key: const ValueKey('supplier-party-unlink'),
            onPressed: () => _act(context, ref, () => ref
                .read(supplierRepositoryProvider)
                .unlinkMember(supplier.id, link.personId)),
            child: Text(l10n.supplierPartyUnlink),
          );
    final Widget tile;
    if (link != null) {
      final member = link.memberId;
      tile = ListTile(
        key: const ValueKey('supplier-party-member'),
        leading: const Icon(Icons.person_outline),
        title: Text(member == null ? l10n.supplierPartyNoMember : l10n.supplierPartyIsMember(names[member] ?? '')),
        subtitle: Text(l10n.supplierPartyNoNetting),
        trailing: unlink,
      );
    } else if (mayLink) {
      tile = ListTile(
        key: const ValueKey('supplier-party-none'),
        leading: const Icon(Icons.person_add_alt_outlined),
        title: Text(l10n.supplierPartyQuestion),
        subtitle: Text(l10n.supplierPartyNoNetting),
        trailing: TextButton(
          key: const ValueKey('supplier-party-link'),
          onPressed: () => _pick(context, ref, names),
          child: Text(l10n.supplierPartyLink),
        ),
      );
    } else {
      return const SizedBox.shrink();
    }
    return Card(margin: EdgeInsets.zero, child: tile);
  }

  /// The members to choose from, the likely one first: one whose name is the supplier's name or contact, computed
  /// here and never stored.
  Future<void> _pick(BuildContext context, WidgetRef ref, Map<String, String> names) async {
    final l10n = context.l10n;
    bool likely(String name) {
      final n = name.trim().toLowerCase();
      return n.isNotEmpty && (n == supplier.name.trim().toLowerCase() || n == supplier.contact.trim().toLowerCase());
    }

    final ids = names.keys.toList()
      ..sort((a, b) {
        final byLikely = (likely(names[b]!) ? 1 : 0) - (likely(names[a]!) ? 1 : 0);
        return byLikely != 0 ? byLikely : names[a]!.compareTo(names[b]!);
      });
    final picked = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l10n.supplierPartyPickTitle),
        children: [
          for (final id in ids)
            ListTile(
              key: ValueKey('supplier-party-pick-$id'),
              title: Text(names[id]!),
              subtitle: likely(names[id]!) ? Text(l10n.supplierPartySuggested) : null,
              onTap: () => Navigator.of(context).pop(id),
            ),
        ],
      ),
    );
    if (picked == null || !context.mounted) return;
    await _act(context, ref, () => ref.read(supplierRepositoryProvider).linkToMember(supplier.id, picked));
  }

  Future<void> _act(BuildContext context, WidgetRef ref, Future<void> Function() act) async {
    final l10n = context.l10n;
    try {
      await act();
      ref.invalidate(supplierPartyMembersProvider(workspaceId));
    } on Object catch (e, st) {
      TraceLogger.instance.log(TraceLevel.warn, 'money', 'supplier link refused', error: e, stackTrace: st);
      ref.invalidate(supplierPartyMembersProvider(workspaceId));
      if (!context.mounted) return;
      AppSnack.error(context, _problemText(l10n, supplierPartyLinkProblemOf(refusalCodeOf(e).code)));
    }
  }
}

String _problemText(AppLocalizations l10n, SupplierPartyLinkProblem? problem) => switch (problem) {
  SupplierPartyLinkProblem.notAllowed => l10n.supplierPartyNotAllowed,
  SupplierPartyLinkProblem.gone => l10n.supplierPartyGone,
  SupplierPartyLinkProblem.changed => l10n.supplierPartyChanged,
  null => l10n.supplierPartyFailed,
};

/// #4690 -- on a member's record: the supplier they also are, for those who read the suppliers. Nothing for anyone
/// else.
class SupplierRoleTile extends ConsumerWidget {
  const SupplierRoleTile({super.key, required this.workspaceId, required this.memberId});

  final String workspaceId;
  final String memberId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final links = ref.watch(supplierPartyMembersProvider(workspaceId)).value ?? const [];
    final suppliers = ref.watch(suppliersProvider(workspaceId)).value ?? const [];
    final ids = {for (final l in links) if (l.memberId == memberId) l.supplierId};
    final supplier = suppliers.where((s) => ids.contains(s.id)).firstOrNull;
    if (supplier == null) return const SizedBox.shrink();
    return ListTile(
      key: ValueKey('member-role-supplier-${supplier.id}'),
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.local_shipping_outlined),
      title: Text(context.l10n.memberRoleSupplier(supplier.name)),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push('${Routes.moneySuppliers}/${Uri.encodeComponent(supplier.id)}'),
    );
  }
}
