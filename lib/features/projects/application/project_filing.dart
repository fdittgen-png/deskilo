// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One new record over every press of Save of its form. When the answer to the first press was lost and the person typed
// something else before the second, the server already holds the record as first sent. These steps make it one record
// with the last values, and what they learned is kept here, so a press that was cut off goes on where it stopped.
import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/trace/trace_logger.dart';
import '../data/project_repository.dart';
import '../domain/project.dart';
import '../domain/project_draft.dart';

/// What is known of the record a form files under [id].
class ProjectFiling {
  ProjectFiling(this.id);

  /// The id the next request files the record under.
  String id;

  /// The project stands with other values: it is changed from now on. Asking for it again with the first values would
  /// be answered as done, although others stand.
  bool _stands = false;

  /// The facts any press sent: one taken back since is sent too, so it does not stay as first sent.
  final _facts = <ProjectFact>{};

  /// The entry that stands with other values and is still to be taken out.
  String? _outdated;

  /// Files [draft] as a new project, or as the change of the one an earlier press made.
  Future<void> project(ProjectRepository repository, String workspace, ProjectDraft draft) async {
    _facts.addAll(draft.changedFacts(null));
    final filed = draft.sending({..._facts});
    if (!_stands) {
      if (await _filed(() => repository.create(workspace, filed))) return;
      _stands = true;
    }
    await repository.update(workspace, filed);
  }

  /// Files [draft] as a new entry. One an earlier press made with other values is taken out first and filed anew under
  /// an id of its own.
  Future<void> entry(ProjectRepository repository, String workspace, ProjectEntryDraft draft) async {
    if (_outdated == null) {
      if (await _filed(() => repository.add(workspace, draft.under(id), converting: false))) return;
      _outdated = id;
      id = newRequestId();
    }
    // refused when a document was made from it meanwhile: it then stays to be taken out ([entryOnDocument])
    await repository.remove(workspace, id: _outdated!, project: draft.project);
    _outdated = null;
    await repository.add(workspace, draft.under(id), converting: false);
  }

  /// Runs [send]; false when the server holds something else under this id.
  static Future<bool> _filed(Future<void> Function() send) async {
    try {
      await send();
      return true;
    } on Object catch (e, st) {
      if (serverErrorCode(e) != DkCode.dkg30) rethrow;
      TraceLogger.instance.log(
        TraceLevel.info,
        'projects',
        'filed before with other values',
        error: e,
        stackTrace: st,
      );
      return false;
    }
  }
}
