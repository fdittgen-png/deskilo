// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../money/domain/billing_customer.dart';
import '../../money/providers/billing_customer_providers.dart';
import '../../money/providers/supplier_providers.dart';
import '../domain/project.dart';
import '../domain/project_milestone.dart';

/// A customer or a supplier as the projects know them: an [active] one is offered for new work, any other is only named
/// where a project or an entry holds it. [wasMember] is until when a customer who left was a member; null for anybody else.
typedef ProjectContact = ({String name, bool active, ({DateTime? until})? wasMember});

/// The names the projects show for the customers [all], by subject id, the archived ones too.
Map<String, String> projectCustomerNames(List<BillingParty> all) => {for (final c in all) c.subjectId: c.displayName};

/// The billing customers of a workspace, by subject id.
final projectCustomersProvider = Provider.autoDispose.family<AsyncValue<Map<String, ProjectContact>>, String>(
  (ref, workspace) => ref
      .watch(billingCustomersProvider(workspace))
      .whenData((all) => {for (final c in all) c.subjectId: (name: c.displayName, active: !c.archived, wasMember: c.wasMember)}),
);

/// The suppliers of a workspace, by supplier id.
final projectSuppliersProvider = Provider.autoDispose.family<AsyncValue<Map<String, ProjectContact>>, String>(
  (ref, workspace) => ref
      .watch(suppliersProvider(workspace))
      .whenData((all) => {for (final s in all) s.id: (name: s.name, active: s.isActive, wasMember: null)}),
);

/// The names a form offers of [all], by id: the active ones, and the one of [held], the id its record holds already.
Map<String, String> offeredContacts(Map<String, ProjectContact> all, {required String? held}) => {
  for (final MapEntry(:key, :value) in all.entries)
    if (value.active || key == held) key: value.name,
};

/// The names the projects show for the ids they hold: every billing customer and every supplier, also one that is
/// offered for nothing new any more. [partial] when one of the two reads failed, so a missing name is not taken for a
/// missing contact.
class ProjectContacts {
  const ProjectContacts({
    required this.customers,
    required this.suppliers,
    this.partial = false,
  });

  /// Customer name by subject id.
  final Map<String, String> customers;

  /// Supplier name by supplier id.
  final Map<String, String> suppliers;
  final bool partial;
}

/// The names the projects of [workspaceId] show, watched by [ref]: the list
/// and an open project read them the same way.
ProjectContacts watchProjectContacts(WidgetRef ref, String workspaceId) {
  final customers = ref.watch(projectCustomersProvider(workspaceId));
  final vendors = ref.watch(projectSuppliersProvider(workspaceId));
  Map<String, String> names(Map<String, ProjectContact>? all) => {
    for (final MapEntry(:key, :value) in {...?all}.entries) key: value.name,
  };
  return ProjectContacts(
    customers: names(customers.value),
    suppliers: names(vendors.value),
    // #4414 kept: names are optional on these pages; they say some are missing
    partial: customers.hasError || vendors.hasError,
  );
}

/// Asks which of the milestones [known] an [entry] is for.
typedef ProjectMilestoneAsk = void Function(ProjectEntry entry, List<ProjectMilestone> known);

/// What a person can do with an entry of the open project.
class ProjectEntryActions {
  const ProjectEntryActions({
    required this.logTime,
    required this.bill,
    required this.remove,
    required this.openDraft,
    required this.openBill,
    required this.done,
    required this.reopen,
    required this.assign,
    this.order,
    this.setBillable,
    this.milestone,
  });

  /// Asks which milestone an entry is for; null on a closed project, and while the business has no milestones.
  final ProjectMilestoneAsk? milestone;

  /// Turns a scheduled event into billable time; null on a closed project, which takes no new work.
  final ValueChanged<ProjectEntry>? logTime;

  /// Makes the entry's draft documents; null on a closed project, which takes no invoice and no bill.
  final ValueChanged<ProjectEntry>? bill;

  /// Removes the entry, after asking.
  final ValueChanged<ProjectEntry> remove;

  /// Opens the entry's sales draft or issued invoice.
  final ValueChanged<ProjectEntry> openDraft;

  /// Opens the entry's supplier bill.
  final ValueChanged<ProjectEntry> openBill;

  /// Says that an event was done today, and that it is open again.
  final ValueChanged<ProjectEntry> done, reopen;

  /// Asks who is to do an event.
  final ValueChanged<ProjectEntry> assign;

  /// Opens a new purchase order to the supplier on the team; null for a person who may not order.
  final ValueChanged<ProjectEntry>? order;

  /// Says whether anybody is billed for a time or a sale; null on a closed project, which takes no change.
  final void Function(ProjectEntry entry, {required bool billable})? setBillable;
}
