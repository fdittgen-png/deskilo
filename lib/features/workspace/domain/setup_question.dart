// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The plain questions about a business, one row each: whom it is asked of, what such a business usually answers, the one
// feature that says today's answer, and what a yes brings beside the levels. Data rather than code: the setup page, the
// opening answers and the plan read this table. The levels an answer calls for stand in `setup_recommendation.dart`;
// legal obligations are not asked, they come from the tax reference data (`setup_obligations.dart`). Pure Dart.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import 'business_kind_proposal.dart' show countryHasTill;
import 'known_business_kind.dart';
import 'workspace_feature.dart';

/// The groups the setup questions unfold in.
enum SetupQuestionArea { bookings, money, operations }

/// One question of the setup: a fact the owner states about the business with yes or no.
@immutable
class SetupQuestion {
  const SetupQuestion(
    this.id, {
    required this.area,
    required this.askedOf,
    this.usualYes = const {},
    this.standsFor,
    this.onlyAfter = const {},
    this.brings = const {},
    this.needsTill = false,
    this.firstAskedOf = const {},
    this.decidedYesFor = const {},
  });

  /// Stable id (`issue_invoices`, ...); what a journey, a file and the words store.
  final String id;

  /// The group it unfolds in.
  final SetupQuestionArea area;

  /// The kinds of business it is asked of.
  final Set<KnownBusinessKind> askedOf;

  /// The kinds that usually answer yes: the answer it opens with where nothing else says one.
  final Set<KnownBusinessKind> usualYes;

  /// The one feature that says whether the business does it today; null where no feature does, and the answer is kept.
  final WorkspaceFeature? standsFor;

  /// The questions of which one must be yes before this one makes sense; empty when it stands alone.
  final Set<String> onlyAfter;

  /// The additions a yes asks for and a no takes out, by id.
  final Set<String> brings;

  /// Whether it is asked only in a country whose till this app has rules for.
  final bool needsTill;

  /// The kinds that are asked it before their business exists, on the page "How do you work?".
  final Set<KnownBusinessKind> firstAskedOf;

  /// The kinds that do this by what they are: a new business of one of them is not asked, its answer is yes.
  final Set<KnownBusinessKind> decidedYesFor;

  /// Whether [stored] says the business does this today, as far as its [country] offers it.
  bool isDoneBy(Set<WorkspaceFeature> stored, {String? country}) {
    final feature = standsFor;
    return feature != null &&
        stored.contains(feature) &&
        featureAvailableIn(featureManifest[feature]?.availableIn, country) &&
        fitsCountry(country);
  }

  /// Whether a business of [country] can be asked it at all; a country that is not known restricts nothing.
  bool fitsCountry(String? country) => !needsTill || countryHasTill(country);
}

/// Every kind this app knows but [left]. A kind that is added later is asked these questions without a change here.
Set<KnownBusinessKind> _allBut(Set<KnownBusinessKind> left) => {...KnownBusinessKind.values}..removeAll(left);

const _all = {...KnownBusinessKind.values};
const _placeKinds = {KnownBusinessKind.coworking, KnownBusinessKind.studio};
const _orderKinds = {KnownBusinessKind.freelancer, KnownBusinessKind.service, KnownBusinessKind.shop};
const _projectKinds = {KnownBusinessKind.freelancer, KnownBusinessKind.service};
const _memberKinds = {..._placeKinds, KnownBusinessKind.association};
const _appointmentKinds = {KnownBusinessKind.studio, KnownBusinessKind.practice, KnownBusinessKind.salon};
const _counterKinds = {..._memberKinds, KnownBusinessKind.salon, KnownBusinessKind.shop};
const _customersComeTo = {
  KnownBusinessKind.studio,
  KnownBusinessKind.practice,
  KnownBusinessKind.salon,
  KnownBusinessKind.service,
};

/// Every question, in the order it is asked; a question stands after the ones it depends on.
final List<SetupQuestion> setupQuestionTable = [
  const SetupQuestion(
    'books_places',
    area: SetupQuestionArea.bookings,
    askedOf: _placeKinds,
    usualYes: {KnownBusinessKind.coworking},
    standsFor: WorkspaceFeature.placeBooking,
    firstAskedOf: {KnownBusinessKind.studio},
    decidedYesFor: {KnownBusinessKind.coworking},
  ),
  const SetupQuestion(
    'several_rooms_or_sites',
    area: SetupQuestionArea.bookings,
    askedOf: _placeKinds,
    standsFor: WorkspaceFeature.meetingRooms,
    onlyAfter: {'books_places'},
  ),
  SetupQuestion(
    'gives_sessions',
    area: SetupQuestionArea.bookings,
    askedOf: _allBut({KnownBusinessKind.shop}),
    usualYes: _appointmentKinds,
    standsFor: WorkspaceFeature.sessions,
    brings: const {'sessions'},
    firstAskedOf: const {
      KnownBusinessKind.coworking,
      KnownBusinessKind.freelancer,
      KnownBusinessKind.service,
      KnownBusinessKind.association,
    },
    decidedYesFor: _appointmentKinds,
  ),
  const SetupQuestion(
    'approve_bookings',
    area: SetupQuestionArea.bookings,
    askedOf: {
      KnownBusinessKind.coworking,
      KnownBusinessKind.studio,
      KnownBusinessKind.practice,
      KnownBusinessKind.salon,
    },
    onlyAfter: {'books_places', 'gives_sessions'},
  ),
  const SetupQuestion(
    'door_tablet',
    area: SetupQuestionArea.bookings,
    askedOf: _placeKinds,
    standsFor: WorkspaceFeature.kioskMode,
    onlyAfter: {'books_places', 'gives_sessions'},
    brings: {'door_tablet'},
  ),
  const SetupQuestion(
    'issue_invoices',
    area: SetupQuestionArea.money,
    askedOf: _all,
    usualYes: _all,
    standsFor: WorkspaceFeature.invoicing,
    firstAskedOf: _counterKinds,
    decidedYesFor: {KnownBusinessKind.practice, ..._projectKinds},
  ),
  const SetupQuestion(
    'members_owe_money',
    area: SetupQuestionArea.money,
    askedOf: _memberKinds,
    usualYes: _memberKinds,
    brings: {'member_invoices'},
    firstAskedOf: _memberKinds,
  ),
  const SetupQuestion(
    'sells_at_counter',
    area: SetupQuestionArea.money,
    askedOf: _counterKinds,
    usualYes: {KnownBusinessKind.shop},
    standsFor: WorkspaceFeature.counterReceipts,
    brings: {'till'},
    needsTill: true,
    firstAskedOf: _counterKinds,
  ),
  const SetupQuestion(
    'makes_quotes',
    area: SetupQuestionArea.money,
    askedOf: _orderKinds,
    usualYes: _projectKinds,
    standsFor: WorkspaceFeature.customerQuotes,
    brings: {'quotes'},
    firstAskedOf: _orderKinds,
  ),
  const SetupQuestion(
    'takes_orders',
    area: SetupQuestionArea.money,
    askedOf: _orderKinds,
    standsFor: WorkspaceFeature.salesOrders,
    brings: {'orders'},
    firstAskedOf: _orderKinds,
  ),
  const SetupQuestion(
    'runs_projects',
    area: SetupQuestionArea.money,
    askedOf: _projectKinds,
    usualYes: _projectKinds,
    standsFor: WorkspaceFeature.serviceFulfilment,
    brings: {'projects'},
    firstAskedOf: _projectKinds,
  ),
  const SetupQuestion(
    'pay_online',
    area: SetupQuestionArea.money,
    askedOf: _all,
    usualYes: _customersComeTo,
    standsFor: WorkspaceFeature.onlinePayments,
  ),
  const SetupQuestion(
    'vat_registered',
    area: SetupQuestionArea.money,
    askedOf: _all,
    usualYes: {
      KnownBusinessKind.coworking,
      KnownBusinessKind.studio,
      KnownBusinessKind.salon,
      KnownBusinessKind.shop,
      KnownBusinessKind.service,
    },
    firstAskedOf: _all,
  ),
  const SetupQuestion(
    'tracks_purchases',
    area: SetupQuestionArea.operations,
    askedOf: _all,
    usualYes: _all,
    standsFor: WorkspaceFeature.purchases,
  ),
  const SetupQuestion(
    'keeps_stock',
    area: SetupQuestionArea.operations,
    askedOf: {KnownBusinessKind.shop, KnownBusinessKind.salon, KnownBusinessKind.service},
    usualYes: {KnownBusinessKind.shop},
    standsFor: WorkspaceFeature.stockManagement,
    brings: {'stock'},
    firstAskedOf: {KnownBusinessKind.salon, KnownBusinessKind.shop, KnownBusinessKind.service},
  ),
  const SetupQuestion(
    'keep_books',
    area: SetupQuestionArea.operations,
    askedOf: _all,
    standsFor: WorkspaceFeature.accountingBook,
  ),
  SetupQuestion(
    'several_sites',
    area: SetupQuestionArea.operations,
    askedOf: _allBut({KnownBusinessKind.freelancer}),
    standsFor: WorkspaceFeature.multiSite,
    brings: const {'sites'},
  ),
  const SetupQuestion(
    'public_page',
    area: SetupQuestionArea.operations,
    askedOf: _all,
    usualYes: _customersComeTo,
    standsFor: WorkspaceFeature.publicListings,
  ),
  const SetupQuestion('association', area: SetupQuestionArea.operations, askedOf: _placeKinds),
  SetupQuestion(
    'organised',
    area: SetupQuestionArea.operations,
    askedOf: _allBut({KnownBusinessKind.freelancer}),
    standsFor: WorkspaceFeature.customRoles,
  ),
  const SetupQuestion(
    'keeps_client_records',
    area: SetupQuestionArea.operations,
    askedOf: {KnownBusinessKind.practice, KnownBusinessKind.salon, KnownBusinessKind.studio},
    usualYes: {KnownBusinessKind.practice},
    standsFor: WorkspaceFeature.clientRecords,
    brings: {'client_records'},
  ),
  SetupQuestion(
    'employs_people',
    area: SetupQuestionArea.operations,
    askedOf: _allBut({KnownBusinessKind.freelancer}),
    standsFor: WorkspaceFeature.employees,
    brings: const {'staff'},
  ),
];

/// The ids of [setupQuestionTable], in the order they are asked.
@visibleForTesting
final List<String> setupQuestions = [for (final q in setupQuestionTable) q.id];

final Map<String, SetupQuestion> _byId = {for (final q in setupQuestionTable) q.id: q};

/// The question [id] names; null for one this app does not ask.
SetupQuestion? setupQuestionOf(String id) => _byId[id];

/// The owner's answers: the ids of the questions answered yes, every other one is a no.
@immutable
class SetupAnswers {
  const SetupAnswers([this.yes = const {}]);

  /// The answers as stored (`workspace_setup_journeys.answers`): a question missing is a no, and one this app does not
  /// ask is ignored.
  factory SetupAnswers.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'setup answers');
    return SetupAnswers({
      for (final q in setupQuestions)
        if (r.boolOr(q, fallback: false)) q,
    });
  }

  /// The ids answered yes.
  final Set<String> yes;

  /// The answer to [question], one of [setupQuestions].
  bool operator [](String question) => _byId.containsKey(question)
      ? yes.contains(question)
      : throw ArgumentError.value(question, 'question', 'not asked');

  /// These answers with [question] answered [yes] or no.
  SetupAnswers withAnswer(String question, {required bool yes}) =>
      SetupAnswers(yes ? {...this.yes, question} : ({...this.yes}..remove(question)));

  /// These answers without the ones that make no sense: a yes that stands only after questions that are all no counts
  /// as no. The table names a question after the ones it depends on, so one round settles a chain.
  SetupAnswers get settled {
    final kept = <String>{};
    for (final q in setupQuestionTable) {
      if (yes.contains(q.id) && (q.onlyAfter.isEmpty || q.onlyAfter.any(kept.contains))) kept.add(q.id);
    }
    return SetupAnswers(kept);
  }

  /// Every question and its answer, as stored.
  Map<String, bool> toJson() => {for (final q in setupQuestions) q: yes.contains(q)};

  @override
  bool operator ==(Object other) =>
      other is SetupAnswers && other.yes.length == yes.length && other.yes.containsAll(yes);

  @override
  int get hashCode => Object.hashAllUnordered(yes);

  @override
  String toString() => 'SetupAnswers($yes)';
}

/// The questions a business sees: those asked of one of its [kinds] (null: it never said one, so all of them), or whose
/// feature [stored] has on, or that were a yes when the page opened ([opening]); and of these, the ones that make sense
/// after the [answers] before them. The [country] leaves out what it has no rules for.
List<SetupQuestion> shownSetupQuestions({
  required SetupAnswers answers,
  required SetupAnswers opening,
  required Set<WorkspaceFeature> stored,
  required Set<KnownBusinessKind>? kinds,
  String? country,
}) {
  final now = answers.settled;
  return [
    for (final q in setupQuestionTable)
      if (q.fitsCountry(country) &&
          (kinds == null ||
              q.askedOf.any(kinds.contains) ||
              q.isDoneBy(stored, country: country) ||
              opening.yes.contains(q.id)) &&
          (q.onlyAfter.isEmpty || q.onlyAfter.any(now.yes.contains)))
        q,
  ];
}
