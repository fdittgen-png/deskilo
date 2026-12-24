// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3631 (studio S2) -- what whoever manages the services does to the timetable: add an entry, change it from the revision
// read, retire it; set how many weeks ahead the sessions are made. The server decides (1074); what it refused comes back as
// its code, its detail and the day it names, for the words of the refusal.
import 'package:meta/meta.dart';

import '../../../core/data/server_error.dart';
import '../../../core/trace/guarded.dart';
import '../domain/first_class.dart';
import '../domain/session_timetable.dart';

/// What the server refused: its code, its detail, and the local day a clash falls on.
@immutable
class TimetableRefusal {
  const TimetableRefusal({this.code, this.details, this.day});

  final String? code;
  final String? details;
  final String? day;
}

/// A save: what the server made, or what it refused.
typedef TimetableOutcome = ({TimetableSaved? saved, TimetableRefusal? refusal});

class SessionTimetableCommands {
  const SessionTimetableCommands(this._repository);

  final SessionTimetableRepository _repository;

  /// A new entry (no [id]) or the change of [id] from [revision].
  Future<TimetableOutcome> saveEntry(
    String workspaceId,
    TimetableEntryDraft draft, {
    String? id,
    int? revision,
  }) => _saved(() => _repository.saveEntry(workspaceId, draft, id: id, expectedRevision: revision));

  /// A class with its weekly entries in one write. [requestId] is that of the form: sent again after a lost answer, it makes
  /// nothing twice.
  Future<TimetableOutcome> saveFirstClass(String workspaceId, FirstClass draft, {required String requestId}) =>
      _saved(() => _repository.saveFirstClass(workspaceId, draft, requestId: requestId));

  /// What became of [write]: what the server made, or what it refused.
  Future<TimetableOutcome> _saved(Future<TimetableSaved> Function() write) async {
    TimetableSaved? saved;
    TimetableRefusal? refusal;
    final failed = await guardSave(
      domain: 'sessions',
      message: 'save timetable entry failed',
      action: () async {
        saved = await write();
      },
      problem: (e) {
        refusal = TimetableRefusal(
          code: serverErrorCode(e),
          details: serverErrorDetails(e),
          day: serverErrorHint(e),
        );
        return 'refused';
      },
    );
    return (
      saved: failed == null ? saved : null,
      refusal: failed == null ? null : refusal,
    );
  }

  /// [entry] as it stands, with everybody who leads it by name: what takes a change of its teacher back, because the server
  /// lets the new one take the place of who led it, and knows afterwards only the others. Null when it could not be read.
  Future<TimetableEntryDraft?> asLed(String workspaceId, TimetableEntry entry) => guardRead(
    domain: 'sessions',
    message: 'read who leads a class failed',
    read: () async => entry.draft.copyWith(leaders: (await _repository.leadersOf(workspaceId, entry.id))?.leaders),
    fallback: (_) => null,
  );

  /// How many weeks ahead the sessions are made; null when it was not saved.
  Future<bool> setWeeksAhead(String workspaceId, int weeks) async =>
      await guardSave(
        domain: 'sessions',
        message: 'save weeks ahead failed',
        action: () => _repository.setWeeksAhead(workspaceId, weeks),
        problem: (_) => 'failed',
      ) ==
      null;
}
