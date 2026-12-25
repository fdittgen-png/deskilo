// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the projects feature caches, by table. Composed in
// lib/app/realtime_invalidations.dart. The tables of the projects are not on the
// change feed: their rows serve this app's own writes (savedTo).
import '../../../core/realtime/invalidation_registry.dart';
import 'project_providers.dart';
import 'project_schedule_providers.dart';

/// The reads of the projects feature that show each table.
final projectsInvalidations = [
  InvalidationContribution(const ['freelance_projects', 'project_entries'], [projectBookProvider]),
  // an invoice issued, voided, credited or paid moves the sales on and changes what is unpaid
  InvalidationContribution(
    const ['freelance_projects', 'project_entries', 'invoices', 'invoice_matches'],
    [projectOverviewProvider],
  ),
  InvalidationContribution(const ['customer_orders', 'invoices'], [projectOrdersInvoicedProvider]),
  InvalidationContribution(const ['project_tasks', 'project_task_links'], [projectScheduleProvider]),
];
