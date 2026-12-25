// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the server refused of a project or an entry, read once from the keys of its refusal, so a form says it in its own
// words and never in the server's.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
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
  final raw = serverErrorDetails(error);
  if (raw == null) return null;
  try {
    final r = JsonReader.of(jsonDecode(raw), context: DkCode.dkg11);
    return (
      field: RefusedField.of(r.stringOrNull('field')),
      reason: r.stringOr('reason'),
      digits: r.intOrNull('digits'),
      entries: r.intOrNull('entries'),
    );
  } on Object catch (e, st) {
    // a detail that is not this JSON names no field: the general words stand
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

/// Whether [error] says that the event to be logged as time is one no more.
bool projectEventGone(Object error) => serverErrorCode(error) == DkCode.dk409;
