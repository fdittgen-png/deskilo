// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the server refused of a project or an entry, read once from the keys of its refusal, so a form says it in its own
// words and never in the server's.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../core/cache/read_failure.dart' show refusesTheReader;
import '../../../core/codes/dk_code.dart';
import '../../../core/codes/pg_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/failure/app_failure.dart';
import '../../../core/trace/trace_logger.dart';

/// What the server names in a refusal: a value a person typed, or what an action needed.
enum RefusedField {
  title('title'),
  label('label'),
  place('place'),
  starts('starts'),
  day('day'),
  ends('ends'),
  atTime('at_time'),
  minutes('minutes'),
  hours('hours'),
  budget('budget'),
  sell('sell'),
  cost('cost'),
  costNet('cost_net'),
  supplier('supplier'),
  category('category'),
  lead('lead'),
  supply('supply'),
  placeCountry('place_country'),
  vatRate('vat_rate_id'),
  costBudget('cost_budget'),

  /// How much a sale is of, in which unit, and of which item and variant of the business.
  quantity('quantity'),
  unit('unit'),
  item('item'),
  variant('variant'),

  /// Whether anybody is billed for the entry.
  billable('billable'),

  /// The work chosen for an invoice.
  entries('entries'),

  /// Who does the entry.
  worker('worker'),

  /// What the member's place on the team holds: without a rate they record no time.
  team('team'),

  /// The entry itself, by its id.
  id('id'),

  /// The project itself, which is no longer there.
  project('project'),

  /// The invoice draft asked for.
  draft('draft'),

  /// The action itself, which the entry does not take.
  action('op'),

  /// The price of a milestone, and the milestone work is for.
  amount('amount'),
  milestone('milestone'),

  /// The booking an event is made of.
  reservation('reservation'),

  /// Anything else: the general words say it.
  unknown('');

  const RefusedField(this.wire);

  /// The server's name of it.
  final String wire;

  /// The field the server named [wire].
  static RefusedField of(String? wire) => values.firstWhere((f) => f.wire == wire, orElse: () => unknown);
}

/// A value the server refused by the name of its [field] and the [reason]; [digits] are the decimals an amount may have,
/// [entries] how many entries new dates would leave outside the project.
typedef ProjectRefusal = ({RefusedField field, String reason, int? digits, int? entries});

/// The refusal [error] is, or null when it names no field.
ProjectRefusal? projectRefusalOf(Object error) {
  if (serverErrorCode(error) != DkCode.dkg11) return null;
  final r = _detailOf(error);
  if (r == null) return null;
  return (
    field: RefusedField.of(r.stringOrNull('field')),
    reason: r.stringOr('reason'),
    digits: r.intOrNull('digits'),
    // of an invoice it is the list of the work that was refused
    entries: switch (r.raw('entries')) {
      final num n => n.toInt(),
      _ => null,
    },
  );
}

/// The keys the server sent with the refusal [error]; null when it sent none.
JsonReader? _detailOf(Object error) {
  final raw = serverErrorDetails(error);
  if (raw == null) return null;
  try {
    return JsonReader.of(jsonDecode(raw), context: 'project refusal');
  } on Object catch (e, st) {
    // a detail that is not this JSON names nothing: the general words stand
    TraceLogger.instance.log(
      TraceLevel.debug,
      'projects',
      'refusal detail unread',
      error: e,
      stackTrace: st,
    );
    return null;
  }
}

/// How many entries the refused dates would leave outside the project, or null when [error] is not that refusal.
int? entriesOutsideProject(Object error) => switch (projectRefusalOf(error)?.entries) {
  final n? when n > 0 => n,
  _ => null,
};

/// Why work that was chosen is on no new invoice.
enum ProjectNotReady {
  /// Somebody put it on a draft meanwhile.
  inReview('in_review'),

  /// It is on an issued invoice.
  invoiced('invoiced'),

  /// Nobody is billed for it.
  notBillable('not_billable'),

  /// It is a supplier's work, and the person does not manage purchases.
  supplier('supplier'),

  /// The project has no such entry any more, or the server names a reason this app does not know.
  unknown('unknown');

  const ProjectNotReady(this.wire);

  /// The server's name of it.
  final String wire;

  /// The reason the server calls [wire].
  static ProjectNotReady of(String wire) => values.firstWhere((v) => v.wire == wire, orElse: () => unknown);
}

/// An entry that was refused on an invoice: its [id], [why], and the [draft] it stands on.
typedef ProjectRefusedEntry = ({String id, ProjectNotReady why, String? draft});

/// The chosen entries that are not ready, when [error] refused an invoice because of them; else none.
List<ProjectRefusedEntry> projectEntriesNotReady(Object error) => switch (projectRefusalOf(error)) {
  (field: RefusedField.entries, reason: 'not_ready', digits: _, entries: _) => _detailOf(error)!.objects(
    'entries',
    (r) => (id: r.string('id'), why: ProjectNotReady.of(r.string('state')), draft: r.stringOrNull('draft')),
  ),
  _ => const [],
};

/// The first days of the VAT rates the chosen work falls under, `yyyy-mm-dd`, when [error] refused an invoice because they
/// are more than one; else none.
List<String> projectRateDays(Object error) => switch (projectRefusalOf(error)) {
  (field: RefusedField.entries, reason: 'mixed_rates', digits: _, entries: _) => _detailOf(error)!.strings('days'),
  _ => const [],
};

/// The work that keeps a project open: how many entries are ready, how many on a draft or in review, and how many times of
/// members wait for a decision.
typedef ProjectOpenWork = ({int ready, int inReview, int awaiting});

/// How many entries are ready, on a draft and waiting for a decision (none on an older server), when [error] refused to close a project because of them; else null.
ProjectOpenWork? projectOpenWork(Object error) => switch (projectRefusalOf(error)) {
  (field: RefusedField.project, reason: 'open_work', digits: _, entries: _) => switch (_detailOf(error)!) {
    final r => (
      ready: r.intOrNull('ready') ?? 0,
      inReview: r.intOrNull('in_review') ?? 0,
      awaiting: r.intOrNull('awaiting') ?? 0,
    ),
  },
  _ => null,
};

/// Why a project stays open: its [work], and how many [milestones] with a price wait for the customer.
typedef ProjectStaysOpen = ({ProjectOpenWork work, int milestones});

/// How many milestones with a price wait for the customer, when [error] refused to close a project; none otherwise.
int projectWaitingMilestones(Object error) =>
    projectOpenWork(error) == null ? 0 : _detailOf(error)?.intOrNull('milestones') ?? 0;

/// Whether [error] says that the project is closed and takes no work and no invoice.
bool projectClosed(Object error) => switch (projectRefusalOf(error)) {
  (field: RefusedField.project, reason: 'closed', digits: _, entries: _) => true,
  _ => false,
};

/// Whether [error] refused to take out an entry because a document was made from it: the only action it then refuses.
bool entryOnDocument(Object error) => projectRefusalOf(error)?.field == RefusedField.action;

/// Whether [error] says that the invoice draft asked for is no longer there.
bool projectDraftGone(Object error) => projectRefusalOf(error)?.field == RefusedField.draft;

/// What somebody else changed before a save arrived, by the server's name of it.
enum _Overtaken {
  project('project_changed'),
  event('event_changed'),
  milestone('milestone_changed');

  const _Overtaken(this.wire);

  final String wire;

  /// What [error] says was changed: null when it is no such refusal. One that does not name it is the event's, the only
  /// one an older server knows.
  static _Overtaken? by(Object error) {
    if (serverErrorCode(error) != DkCode.dk409) return null;
    final reason = _detailOf(error)?.stringOrNull('reason');
    return values.firstWhere((v) => v.wire == reason, orElse: () => event);
  }
}

/// Whether [error] refused a change of a project because the project is at another revision than the change was made on.
bool projectChanged(Object error) => _Overtaken.by(error) == _Overtaken.project;

/// Whether [error] says that the event is not as the app knew it: it was logged as time already, or somebody else does it.
bool projectEventChanged(Object error) => _Overtaken.by(error) == _Overtaken.event;

/// Whether [error] refused to give an event to somebody because it was done meanwhile.
bool projectEventDone(Object error) => switch (projectRefusalOf(error)) {
  (field: RefusedField.id, reason: 'done', digits: _, entries: _) => true,
  _ => false,
};

/// Whether [error] says that the entry is no longer an event: it was logged as time meanwhile.
bool projectEventLogged(Object error) => switch (projectRefusalOf(error)) {
  (field: RefusedField.id, reason: 'not_an_event', digits: _, entries: _) => true,
  _ => false,
};

/// Whether [error] says that the entry an action is about was taken out.
bool projectEntryGone(Object error) => serverErrorCode(error) == PgCode.noDataFound;

/// Whether [error] refused an act on an entry because somebody was faster, with the entry or by closing its project: what
/// the app shows of it is not so any more.
bool projectEventOvertaken(Object error) =>
    projectEventChanged(error) ||
    projectEventDone(error) ||
    projectEventLogged(error) ||
    projectEntryGone(error) ||
    projectClosed(error);

/// Whether [error] refused who was to do an entry, because they are no active member any more.
bool projectWorkerGone(Object error) => switch (projectRefusalOf(error)) {
  (field: RefusedField.worker, reason: 'unknown', digits: _, entries: _) => true,
  _ => false,
};

/// Why a booking became no event of its project.
enum ProjectBookingRefusal {
  /// Somebody decides about it still.
  undecided(RefusedField.reservation, {'undecided'}),

  /// It was cancelled.
  cancelled(RefusedField.reservation, {'cancelled'}),

  /// It is no booking of this business any more.
  gone(RefusedField.reservation, {'unknown'}),

  /// It belongs to somebody else.
  notTheirs(null, {'booking'}),

  /// The business books no places, or the person may not.
  mayNotBook(null, {'feature', 'right'}),

  /// The person is not on the team of the project.
  notOnTeam(null, {'team'}),

  /// It lies before the project begins or after it ends.
  outsideProject(RefusedField.day, {'outside_project'}),

  /// The project takes no new work.
  closed(RefusedField.project, {'closed'});

  const ProjectBookingRefusal(this.field, this.wires);

  /// The field the server names; null where it refuses the person and not a field.
  final RefusedField? field;

  /// The server's names of the reason.
  final Set<String> wires;

  /// What [error] refused; null for any other failure.
  static ProjectBookingRefusal? of(Object error) {
    final refused = projectRefusalOf(error), person = serverErrorCode(error) == DkCode.dkn01;
    if (!person && refused == null) return null;
    final reason = person ? _detailOf(error)?.stringOrNull('reason') : refused!.reason;
    return values.where((v) => v.field == (person ? null : refused!.field) && v.wires.contains(reason)).firstOrNull;
  }
}

/// Why a change of a milestone, or of what stands under it, was refused.
enum ProjectMilestoneRefusal {
  /// Its line is on a draft, or on an issued invoice: the price and the acceptance stand.
  priceOnDraft(RefusedField.amount, {'line_in_review'}),
  priceInvoiced(RefusedField.amount, {'line_invoiced'}),

  /// The day lies outside the project, is still to come, or comes before the milestone was achieved.
  dayOutside(RefusedField.day, {'outside_project'}),
  dayToCome(RefusedField.day, {'in_future'}),
  dayBefore(RefusedField.day, {'before_achieved'}),

  /// It was put aside, by its own door and where work names it.
  archived(RefusedField.id, {'archived'}),
  takesNoWork(RefusedField.milestone, {'archived', 'unknown'}),

  /// It was achieved once, or work names it: it is put aside instead of removed.
  used(RefusedField.id, {'in_use'}),

  /// Somebody opened it again, or it needs no acceptance any more.
  notToAccept(RefusedField.id, {'not_achieved', 'no_acceptance_needed'}),

  /// Its line, or the work, is on a draft or an invoice.
  onDocument(RefusedField.id, {'not_ready'}),

  /// It is no longer there.
  gone(RefusedField.id, {'unknown'}),

  /// The entry is the line of a milestone: the milestone is opened again instead.
  isLine(RefusedField.id, {'milestone_line'});

  const ProjectMilestoneRefusal(this.field, this.wires);

  final RefusedField field;

  /// The server's names of the reason.
  final Set<String> wires;

  /// What [error] refused; null for any other failure.
  static ProjectMilestoneRefusal? of(Object error) => switch (projectRefusalOf(error)) {
    final refused? => values.where((v) => v.field == refused.field && v.wires.contains(refused.reason)).firstOrNull,
    null => null,
  };
}

/// Whether [error] refused a change of a milestone because somebody else changed it since it was read.
bool projectMilestoneChanged(Object error) => _Overtaken.by(error) == _Overtaken.milestone;

/// Whether [error] says that the project is no longer there.
bool projectGone(Object error) => switch (projectRefusalOf(error)) {
  (field: RefusedField.project, reason: 'unknown', digits: _, entries: _) => true,
  _ => false,
};

/// Whether [error] says that there are no documents of the project for this person: the right to them is missing, the
/// project is gone, or the server is one of before. That one does not know the question and looks for an entry of the
/// project instead.
bool projectDocumentsClosed(Object error) =>
    refusesTheReader(error) ||
    serverErrorCode(error) == DkCode.dkn01 ||
    projectGone(error) ||
    projectEntryGone(error);

/// The server's refusal of a change to a project that is no longer there, for one the app itself finds missing.
const unknownProject = Refusal(
  code: DkCode.dkg11,
  message: 'unknown project',
  details: '{"field": "project", "reason": "unknown"}',
);
