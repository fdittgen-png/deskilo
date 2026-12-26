// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The change of one project over every press of Save of its form. A save names the revision it was made on, so nobody's
// change is written over unseen: where another person changed the project meanwhile, what each changed stands, and only a
// field both gave another value is handed back to be said. What earlier presses came to is kept here, so a save whose
// answer was lost is not taken for somebody else's change.
import '../../../core/backend/write_may_be_saved.dart';
import '../../../core/trace/trace_logger.dart';
import '../data/project_repository.dart';
import '../domain/project.dart';
import '../domain/project_draft.dart';
import 'project_refusal.dart';

/// What is known of a project its form changes, [opened] being what the form was filled with.
class ProjectChange {
  ProjectChange(this.opened)
    : _shown = ProjectDraft.of(opened),
      _held = ProjectDraft.of(opened),
      _revision = opened.revision;

  final Project opened;

  /// What the form was filled with: a value that differs from it is the person's.
  final ProjectDraft _shown;

  /// The project the next save is made on, and its revision; null from a server that counts none.
  ProjectDraft _held;
  int? _revision;

  /// What the person changed at a press that was told of another's change or got no answer: it stays theirs, also when
  /// they type the value of before again.
  final _own = <ProjectPart>{};

  /// The saves made on [_revision] that got no answer: at most one of them stands.
  final _unanswered = <ProjectDraft>[];

  /// How often the project is read again for one press of Save, each time somebody was faster.
  static const _reads = 3;

  /// Files what [draft] changes of the project. Empty once it is filed; else nothing was, and these are the parts somebody
  /// else gave another value. The next call then files the person's values over them.
  Future<Set<ProjectPart>> file(ProjectRepository repository, String workspace, ProjectDraft draft) async {
    final revision = _revision;
    if (revision == null) {
      await _fileUncounted(repository, workspace, draft);
      return const {};
    }
    final own = {..._own, ...draft.changes(_shown)};
    if (await _files(repository, workspace, draft, own)) return const {};
    if (await _earlierStands(repository, workspace) && await _files(repository, workspace, draft, own)) return const {};
    for (var read = 1; ; read++) {
      final others = await _readAgain(repository, workspace, draft, own);
      if (others.isNotEmpty) return others;
      if (await _files(repository, workspace, draft, own, last: read == _reads)) return const {};
    }
  }

  /// Files [draft] with a server that counts no revisions: the project is read once more first, so what the person left
  /// alone is filed as it stands now. When it cannot be read, nothing is filed.
  Future<void> _fileUncounted(ProjectRepository repository, String workspace, ProjectDraft draft) async {
    final now = (await repository.projects(workspace)).project(opened.id);
    await repository.update(workspace, draft.over(now == null ? _shown : ProjectDraft.of(now), draft.changes(_shown)));
  }

  /// Files the parts [own] of [draft] on the project as it is held; false when it changed since, which the [last] try
  /// hands on as the refusal it is.
  Future<bool> _files(
    ProjectRepository repository,
    String workspace,
    ProjectDraft draft,
    Set<ProjectPart> own, {
    bool last = false,
  }) async {
    final filed = draft.over(_held, own);
    try {
      await repository.update(workspace, filed, expected: _revision);
      return true;
    } on Object catch (e, st) {
      if (projectChanged(e) && !last) {
        TraceLogger.instance.log(
          TraceLevel.info,
          'projects',
          'the project changed meanwhile',
          error: e,
          stackTrace: st,
        );
        return false;
      }
      if (writeMayBeSaved(e)) {
        _unanswered.add(filed);
        _own.addAll(own);
      }
      rethrow;
    }
  }

  /// Whether one of the saves without an answer is what changed the project: the server answers the very same save with
  /// the revision it made. The next save is then made on that one. Asked only once the revision moved on, so none of them
  /// can be written now.
  Future<bool> _earlierStands(ProjectRepository repository, String workspace) async {
    for (final earlier in _unanswered.reversed) {
      try {
        final revision = await repository.update(workspace, earlier, expected: _revision);
        _heldNow(earlier, revision);
        return true;
      } on Object catch (e, st) {
        if (!projectChanged(e)) rethrow;
        TraceLogger.instance.log(TraceLevel.info, 'projects', 'not the save that stands', error: e, stackTrace: st);
      }
    }
    return false;
  }

  /// Reads the project again; the next save is made on it. Answers the parts of [own] that somebody else gave a value
  /// other than [draft]'s: a value an unanswered save sent is the person's own.
  Future<Set<ProjectPart>> _readAgain(
    ProjectRepository repository,
    String workspace,
    ProjectDraft draft,
    Set<ProjectPart> own,
  ) async {
    final project = (await repository.projects(workspace)).project(opened.id);
    if (project == null) throw unknownProject;
    final now = ProjectDraft.of(project);
    final others = {
      for (final part in ProjectPart.values)
        if (own.contains(part) && ![_held, draft, ..._unanswered].any((known) => known.sameIn(part, now))) part,
    };
    _heldNow(now, project.revision);
    if (others.isNotEmpty) _own.addAll(own);
    return others;
  }

  /// Keeps [project] at [revision] as what the next save is made on; what was sent on the one before is settled.
  void _heldNow(ProjectDraft project, int? revision) {
    _held = project;
    _revision = revision;
    _unanswered.clear();
  }
}
