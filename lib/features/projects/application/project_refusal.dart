// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the server refused of a project or an entry, read once from the keys of its refusal, so a form says it in its own
// words and never in the server's.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../core/codes/dk_code.dart';
import '../../../core/codes/pg_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/failure/app_failure.dart';
import '../../../core/trace/trace_logger.dart';

/// What the server names in a refusal: a value a person typed, or what an action needed.
enum RefusedField {
  title('title'),
  label('label'),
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
  vatRate('vat_rate_id'),
  costBudget('cost_budget'),

  /// Who does the entry.
  worker('worker'),

  /// The entry itself, by its id.
  id('id'),

  /// The project itself, which is no longer there.
  project('project'),

  /// The invoice draft asked for.
  draft('draft'),

  /// The action itself, which the entry does not take.
  action('op'),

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
    entries: r.intOrNull('entries'),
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

/// Whether [error] refused to take out an entry because a document was made from it: the only action it then refuses.
bool entryOnDocument(Object error) => projectRefusalOf(error)?.field == RefusedField.action;

/// Whether [error] says that the invoice draft asked for is no longer there.
bool projectDraftGone(Object error) => projectRefusalOf(error)?.field == RefusedField.draft;

/// What somebody else changed before a save arrived, by the server's name of it.
enum _Overtaken {
  project('project_changed'),
  event('event_changed');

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

/// Whether [error] refused an act on an event because somebody was faster: what the app shows of it is not so any more.
bool projectEventOvertaken(Object error) =>
    projectEventChanged(error) || projectEventDone(error) || projectEventLogged(error) || projectEntryGone(error);

/// Whether [error] refused who was to do an entry, because they are no active member any more.
bool projectWorkerGone(Object error) => switch (projectRefusalOf(error)) {
  (field: RefusedField.worker, reason: 'unknown', digits: _, entries: _) => true,
  _ => false,
};

/// Whether [error] says that the project is no longer there.
bool projectGone(Object error) => switch (projectRefusalOf(error)) {
  (field: RefusedField.project, reason: 'unknown', digits: _, entries: _) => true,
  _ => false,
};

/// The server's refusal of a change to a project that is no longer there, for one the app itself finds missing.
const unknownProject = Refusal(
  code: DkCode.dkg11,
  message: 'unknown project',
  details: '{"field": "project", "reason": "unknown"}',
);
