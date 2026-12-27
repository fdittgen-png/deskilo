// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where a project stands, as the server reckons it in one answer. Amounts are in the smallest unit of the business's
// currency and before VAT unless they say otherwise. A figure that is null is not known or not the person's to see: it is
// left out and never shown as zero.
import 'project_milestone_day.dart';

/// Whether what was done stays within a budget.
enum ProjectBudgetState {
  within,
  over;

  /// The state the server calls [wire]; null without a budget and for a word this app does not know.
  static ProjectBudgetState? of(String? wire) => values.asNameMap()[wire];
}

/// The sales of a project before VAT, by how far they are.
class ProjectSales {
  const ProjectSales({
    required this.planned,
    required this.ready,
    required this.inReview,
    required this.invoiced,
    required this.paid,
  });

  /// Dated after today.
  final int planned;

  /// Done, and on no draft yet.
  final int ready;

  /// On an invoice draft.
  final int inReview;

  /// On an invoice that is not paid in full.
  final int invoiced;

  /// On an invoice that is paid.
  final int paid;

  /// Everything that is not only planned: what counts against the sales budget.
  int get done => ready + inReview + invoiced + paid;
}

/// The customer orders of a project before VAT. They are no part of its [ProjectSales], which are the work.
class ProjectOrders {
  const ProjectOrders({required this.ordered, required this.invoiced});

  /// What customers ordered and confirmed.
  final int ordered;

  /// What of it stands on invoices, paid or not.
  final int invoiced;
}

/// What a project costs before VAT, for a person who manages purchases.
class ProjectCosts {
  const ProjectCosts({required this.cost, required this.withVat, this.budget, this.margin, this.budgetState});

  /// The costs up to today.
  final int cost;

  /// How many costs were typed with VAT. They are in no sum, and while there is one the [margin] is not known.
  final int withVat;

  /// What the project may cost; null for no limit.
  final int? budget;

  /// The sales done and the orders invoiced, less the costs; null while it is not known.
  final int? margin;

  /// Whether the costs stay within their [budget].
  final ProjectBudgetState? budgetState;
}

/// The next event of a project.
class ProjectNextEvent {
  const ProjectNextEvent({
    required this.id,
    required this.label,
    required this.day,
    required this.minutes,
    this.atTime,
    this.worker,
  });

  final String id, label;

  /// Its day in the business, `yyyy-mm-dd`.
  final String day;

  /// When it starts; null for an event of the whole day.
  final DateTime? atTime;
  final int minutes;

  /// The id of the member who does it; null for nobody.
  final String? worker;
}

/// The figures of one project.
class ProjectOverview {
  const ProjectOverview({
    required this.minutesPosted,
    required this.sales,
    required this.unpaid,
    this.onVoidInvoice = 0,
    this.hoursPlanned,
    this.salesBudget,
    this.budgetState,
    this.next,
    this.costs,
    this.orders,
    this.inOtherCurrency = 0,
    this.percent,
    this.nextMilestone,
  });

  /// The minutes of the time up to today; what is planned for later is not among them.
  final int minutesPosted;

  /// The planned hours; null for none.
  final num? hoursPlanned;
  final ProjectSales sales;

  /// What the customer may be sold; null for no limit.
  final int? salesBudget;

  /// Whether the sales done stay within the [salesBudget].
  final ProjectBudgetState? budgetState;

  /// What is still due on the project's invoices, VAT included.
  final int unpaid;

  /// How many entries are on an invoice that was voided or credited in full; they are in none of the [sales].
  final int onVoidInvoice;

  /// The next event still to come; null when none is planned.
  final ProjectNextEvent? next;

  /// The costs; null for a person who may not see them.
  final ProjectCosts? costs;

  /// The customer orders; null where there is none, or none the person may see.
  final ProjectOrders? orders;

  /// How many documents in another currency stand in none of these figures.
  final int inOtherCurrency;

  /// The weight of the milestones achieved over the weight of all, in percent; null for a project without milestones.
  final int? percent;

  /// The next milestone to achieve; null when none is planned.
  final ProjectNextMilestone? nextMilestone;
}
