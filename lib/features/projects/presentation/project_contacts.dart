// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/foundation.dart';

import '../domain/project.dart';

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
