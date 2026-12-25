// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who does the entry a form files: whether the form asks, whom it offers and in which order, and who is chosen before
// anybody chose. The form draws this and files by it, so what is shown is what is sent.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/domain/member.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/project.dart';
import 'project_editor_state.dart';

/// Who of [members] may be named for the work of a project: the active ones, and no kiosk.
Iterable<Member> projectWorkers(List<Member>? members) =>
    (members ?? const []).where((m) => m.status == MemberStatus.active && !m.isKiosk);

/// The person who uses the app and the members of the business, as they were read.
typedef ProjectPeople = ({AsyncValue<Member?> me, AsyncValue<List<Member>> members});

/// The [ProjectPeople] of the open business.
final projectPeopleProvider = Provider.autoDispose<ProjectPeople>(
  (ref) => (me: ref.watch(myMemberProvider), members: ref.watch(workspaceMembersProvider)),
);

/// What the form of [_editor] asks and offers of who does the entry, among [_people].
class ProjectWorkerOffer {
  const ProjectWorkerOffer(this._editor, this._people);

  final ProjectEditorState _editor;
  final ProjectPeople _people;

  /// The members, for the form to say when they could not be read.
  AsyncValue<List<Member>> get read => _people.members;

  /// The person who uses the app, where they may be named: null while they are not known, and for a kiosk.
  String? get _me => projectWorkers([?_people.me.value]).firstOrNull?.id;

  /// There is more than one person to choose from, or nobody knows because the members could not be read.
  bool get _choice =>
      _editor.knowsTeam &&
      (read.hasError && !read.hasValue || // #4414 kept: the field itself says why, over the shared view
          projectWorkers(read.value).length > 1);

  /// Whether the event the form logs as time names somebody else than the person, known once the person is.
  bool get _somebodyElses => switch (_editor.request.event?.worker) {
    final named? => _editor.knowsTeam && _people.me.hasValue && named != _me,
    null => false,
  };

  /// Whether the form asks if a member or a supplier joins the team.
  bool get sides => _editor.kind == ProjectKind.partner && _choice;

  /// Whether a member joins the team, not a supplier. The form starts there, but for a supplier chosen before the
  /// members were read.
  bool get byMember => sides && (_editor.byMember ?? _editor.supplier == null);

  /// Whether the form asks who does it. A supplier's time is nobody's of the business, and one person alone has nothing
  /// to choose.
  bool get shown => switch (_editor.kind) {
    ProjectKind.partner => byMember,
    // a form of this kind on an event that stands asks nothing else
    ProjectKind.event => _choice || _editor.request.event != null,
    ProjectKind.time => _editor.supplier == null && (_choice || _somebodyElses),
    _ => false,
  };

  /// Who does it, as the form shows it: the one chosen, else who the event names, else the person who uses the app.
  /// Null when the form does not ask or shows nobody chosen; the server's own rule holds then. Null too for the one the
  /// server said has left: somebody else is to be chosen.
  ProjectDoer? get doer {
    final doer = shown ? _editor.doer ?? _start : null;
    return doer?.member != null && doer?.member == _editor.gone ? null : doer;
  }

  /// Whether the form cannot be filed before somebody is chosen: a member who joins the team, and somebody else in the
  /// place of one who has left.
  bool get needed => shown && doer == null && (byMember || _editor.gone != null);

  /// Who is chosen before anybody chose; nobody on the team.
  ProjectDoer? get _start => _editor.kind == ProjectKind.partner
      ? null
      : switch (_editor.request.event?.worker ?? _me) {
          final id? => (member: id),
          null => null,
        };

  /// Who is offered: the person who uses the app, then who is on the project already, then the others in their order. An
  /// event may be nobody's. Who the event names, and who was chosen, stay offered after they left, until the server
  /// refuses them.
  List<ProjectDoer> get offered {
    final active = {for (final m in projectWorkers(read.value)) m.id};
    return [
      for (final id in {
        if (_editor.kind != ProjectKind.partner) ...[?_me, ..._onProject.where(active.contains)],
        ...active,
        ?_editor.request.event?.worker,
        ?_editor.doer?.member,
      })
        if (id != _editor.gone) (member: id),
      if (_editor.kind == ProjectKind.event) (member: null),
    ];
  }

  /// Who is on the project already: its lead, its team, and who does its entries.
  Iterable<String> get _onProject {
    final book = _editor.request.scope.book;
    final entries = book.entriesOf(_editor.project);
    return [
      ?book.project(_editor.project)?.lead,
      for (final e in entries)
        if (e.kind == ProjectKind.partner) ?e.worker,
      for (final e in entries) ?e.worker,
    ];
  }
}
