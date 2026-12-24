// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../money/domain/billing_customer.dart';
import '../../money/providers/billing_customer_providers.dart';
import '../../money/providers/supplier_providers.dart';
import '../domain/project.dart';

/// The names the projects show for the customers [all], by subject id: the active ones.
Map<String, String> projectCustomerNames(List<BillingParty> all) => {
  for (final c in all)
    if (!c.archived) c.subjectId: c.displayName,
};

/// The active billing customers of a workspace, name by subject id.
final projectCustomerNamesProvider = Provider.autoDispose.family<AsyncValue<Map<String, String>>, String>(
  (ref, workspace) => ref.watch(billingCustomersProvider(workspace)).whenData(projectCustomerNames),
);

/// The active suppliers of a workspace, name by supplier id.
final projectSupplierNamesProvider = Provider.autoDispose.family<AsyncValue<Map<String, String>>, String>(
  (ref, workspace) => ref.watch(suppliersProvider(workspace)).whenData(
    (all) => {for (final s in all) if (s.isActive) s.id: s.name},
  ),
);

/// The names the projects show for the ids they hold: the active billing
/// customers and the active suppliers. [partial] when one of the two reads
/// failed, so a missing name is not taken for a missing contact.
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
  final customers = ref.watch(projectCustomerNamesProvider(workspaceId));
  final vendors = ref.watch(projectSupplierNamesProvider(workspaceId));
  return ProjectContacts(
    customers: {...?customers.value},
    suppliers: {...?vendors.value},
    // #4414 kept: names are optional on these pages; they say some are missing
    partial: customers.hasError || vendors.hasError,
  );
}

/// What a person can do with an entry of the open project.
class ProjectEntryActions {
  const ProjectEntryActions({
    required this.logTime,
    required this.bill,
    required this.remove,
    required this.openDraft,
    required this.openBill,
  });

  /// Turns a scheduled event into billable time.
  final ValueChanged<ProjectEntry> logTime;

  /// Makes the entry's draft documents.
  final ValueChanged<ProjectEntry> bill;

  /// Removes the entry, after asking.
  final ValueChanged<ProjectEntry> remove;

  /// Opens the entry's sales draft or issued invoice.
  final ValueChanged<ProjectEntry> openDraft;

  /// Opens the entry's supplier bill.
  final ValueChanged<ProjectEntry> openBill;
}
