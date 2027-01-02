// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1061 slice two — what a document builder used to READ from a
// `WidgetRef`, as a value. The builders take these and a
// `ReportStrings`, nothing else: pure functions of their inputs, so a
// test hands them facts and a CLI could too. The gatherers that fill
// them from the providers live in presentation/report_facts_of.dart.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../../core/time/work_hours.dart';
import '../../events/domain/workspace_event.dart';
import '../../plan/domain/accessory.dart';
import '../../plan/domain/desk.dart';
import '../../plan/domain/floor_plan.dart';
import '../../plan/domain/level.dart';
import '../../plan/domain/office.dart';
import '../../workspace/domain/member.dart';
import '../../workspace/domain/workspace.dart';
import 'fee_band.dart';
import 'invoice_balance.dart';
import 'own_price_groups.dart' show PriceTax;
import 'own_prices.dart';
import 'package.dart';
import 'service_item.dart';
import 'statement.dart';

/// The financial agreement (#494): every standing price of the space.
class AgreementFacts {
  const AgreementFacts({
    required this.now,
    required this.prices,
    this.workspace,
    this.bands = const [],
    this.services = const [],
    this.packages = const [],
    this.levels = const [],
    this.offices = const [],
    this.desks = const [],
    this.accessories = const [],
    this.accessoriesCharged = true,
    this.tax = PriceTax.none,
    this.association = false,
  });

  final DateTime now;

  /// What the member the document is for pays.
  final OwnPrices prices;
  final Workspace? workspace;
  final List<FeeBand> bands;
  final List<ServiceItem> services;

  /// Active packages only — the gatherer filters.
  final List<Package> packages;
  final List<Level> levels;
  final List<Office> offices;
  final List<Desk> desks;
  final List<Accessory> accessories;

  /// Whether the business charges for its accessories at all.
  final bool accessoriesCharged;

  /// The tax the prices hold.
  final PriceTax tax;
  final bool association;
}

/// The member's monthly statement (#476): its sums, the names it prints and the member's conditions (#4522).
class StatementFacts {
  const StatementFacts({
    required this.statement,
    required this.workspaceName,
    required this.memberName,
    required this.periodLabel,
    required this.currencyCode,
    this.workspace,
    this.memberTerms,
    this.settlement,
    this.printedAt,
  });

  final Statement statement;
  final String workspaceName;
  final String memberName;
  final String periodLabel;
  final String currencyCode;
  final Workspace? workspace;

  /// The member's own payment texts and the profile in force (`memberTermsFor`); null: the business's.
  final PaymentTerms? memberTerms;

  /// #4892 — the invoice that covers the month and what it still owes
  /// (`settlementOfPeriod`); null before one does: the ledger's balance.
  final PeriodSettlement? settlement;

  /// The day the statement is made, which it is dated by; null dates it by its
  /// month alone.
  final DateTime? printedAt;
}

/// The monthly payments sheet (#494): what the member paid or declared.
class PaymentsFacts {
  const PaymentsFacts({
    required this.now,
    this.workspace,
    this.me,
    this.ledger = const [],
    this.events = const [],
    this.statement,
  });

  final DateTime now;
  final Workspace? workspace;
  final Member? me;

  /// The member's whole ledger; the builder keeps the period's credits.
  final List<LedgerEntry> ledger;

  /// Every event; the builder keeps the member's pending payments and
  /// expense submissions of the period.
  final List<WorkspaceEvent> events;
  final Statement? statement;
}

/// The workspace report (#494): identity, counts, availability, prices.
class WorkspaceFacts {
  const WorkspaceFacts({
    required this.now,
    this.workspace,
    this.association = false,
    this.levels = const [],
    this.plans = const [],
    this.featureLabels = const [],
    this.membersCount = 0,
    this.bands = const [],
    this.services = const [],
    this.openDays = const [],
    this.hours = WorkHours.defaults,
    this.terms,
  });

  final DateTime now;
  final Workspace? workspace;
  final bool association;

  /// #4522 -- the business's payment terms in force: its default profile's clauses; null without profiles (the business's
  /// own clause texts print, as before).
  final PaymentTerms? terms;
  final List<Level> levels;
  final List<FloorPlan> plans;

  /// The enabled features by their DISPLAY name — the Features screen
  /// owns those words (`featureName`); a document lists them.
  final List<String> featureLabels;
  final int membersCount;
  final List<FeeBand> bands;
  final List<ServiceItem> services;
  final List<int> openDays;
  final WorkHours hours;
}

/// A reminder letter (#472/#474).
class ReminderFacts {
  const ReminderFacts({required this.now, this.workspace, this.memberTerms, this.balance, this.dueAt, this.deadline});

  final DateTime now;
  final Workspace? workspace;
  final PaymentTerms? memberTerms;

  /// #4892 — what the reminded invoice still owes (`invoiceBalanceOf`); null
  /// prints its total as the balance due.
  final InvoiceBalance? balance;

  /// The day the reminded invoice was due; null says nothing of it.
  final DateTime? dueAt;

  /// The day the letter asks to be paid by, or null.
  final DateTime? deadline;
}

/// The seller lines of a legal identity the owner is typing and has not
/// saved yet: laid over the stored identity, they show what the invoice
/// would print once saved.
typedef SellerDraft = ({
  String vatRegime,
  String vatId,
  String legalId,
  String legalForm,
  String registration,
});

/// The setup guide's sample invoice: the workspace that issues it, the
/// identity being typed (null for the stored one) and the rate its one
/// line is taxed at.
class SampleInvoiceFacts {
  const SampleInvoiceFacts({
    required this.now,
    this.workspace,
    this.seller,
    this.vatPercent = 0,
  });

  final DateTime now;
  final Workspace? workspace;
  final SellerDraft? seller;
  final double vatPercent;
}
