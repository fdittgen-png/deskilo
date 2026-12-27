// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the projects feature caches, by table. Composed in
// lib/app/realtime_invalidations.dart. The tables of the projects are not on the
// change feed: their rows serve this app's own writes (savedTo).
import '../../../core/realtime/invalidation_registry.dart';
import 'member_time_providers.dart';
import 'project_milestone_providers.dart';
import 'project_providers.dart';
import 'project_schedule_providers.dart';

/// The reads of the projects feature that show each table.
final projectsInvalidations = [
  InvalidationContribution(const ['freelance_projects'], [projectListProvider]),
  InvalidationContribution(const ['project_entries'], [projectWorkProvider, projectDatedWorkProvider]),
  // the line of a milestone is one of the entries, and is on a draft or invoiced as they are
  InvalidationContribution(
    const ['freelance_projects', 'project_entries', 'project_milestones', 'project_milestone_changes', 'invoices'],
    [projectMilestonesProvider],
  ),
  // a decision on a member's time is an event: the member's page follows it, and so does the project it counts for
  InvalidationContribution(const ['freelance_projects', 'project_entries', 'events'], [memberTimeProvider]),
  // an invoice issued, voided, credited or paid moves the sales on and changes what is unpaid; an order, a purchase order
  // or a bill of the project changes the figures and is one of its documents
  InvalidationContribution(
    const [
      ...['freelance_projects', 'project_entries', 'invoices', 'invoice_matches'],
      ...['customer_orders', 'purchase_orders', 'purchase_documents'],
    ],
    [projectOverviewProvider, projectDocumentsProvider],
  ),
  InvalidationContribution(const ['customer_orders', 'invoices'], [projectOrdersInvoicedProvider]),
  InvalidationContribution(const ['project_tasks', 'project_task_links'], [projectScheduleProvider]),
  // a milestone changes the percentage delivered, and stands on its day in the calendar and in the schedule
  InvalidationContribution(
    const ['project_milestones', 'project_milestone_changes'],
    [projectOverviewProvider, projectDatedWorkProvider, projectScheduleProvider],
  ),
];
