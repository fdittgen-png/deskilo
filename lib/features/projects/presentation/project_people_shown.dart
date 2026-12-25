// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who does what on the open project, in the words its page uses: the names of the lead, of the members on the team and
// of who does an entry. A business of one person is not told that the person does the work, and over a server that does
// not say who does what the page says nothing of it.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/customer_name_text.dart';
import '../../../core/state/keeps_shown_people.dart';
import '../../../core/state/settled_value.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/project.dart';
import '../domain/project_overview.dart' show ProjectNextEvent;
import 'project_worker_choice.dart';

/// The people of the open project by name, and what may be said and asked of who does its work.
class ProjectPeopleShown {
  const ProjectPeopleShown({
    this.names = const {},
    this.leadName,
    this.several = false,
    this.known = false,
    this.failed = false,
  });

  /// The members' names by their ids, as far as they were read.
  final Map<String, String> names;

  /// Who leads the project; null for nobody, and while the name is not known.
  final String? leadName;

  /// The business has more than one active member.
  final bool several;

  /// The server says who does what.
  final bool known;

  /// A name the page needs could not be read.
  final bool failed;

  /// The name of [member]; null for nobody and for one that is not known.
  String? nameOf(String? member) => switch (names[member]) {
    final name? when name.trim().isNotEmpty => name,
    _ => null,
  };

  /// Who does [entry], for its line: an open event without anybody says so. Null where there is nothing to say.
  String? whoDoes(AppLocalizations l10n, ProjectEntry entry) => switch (entry.kind) {
    ProjectKind.time when entry.worker != null => _who(l10n, entry.worker),
    ProjectKind.event when entry.worker != null || !entry.done => _who(l10n, entry.worker),
    _ => null,
  };

  /// Who does the [next] event, for its line.
  String? whoIsNext(AppLocalizations l10n, ProjectNextEvent next) => _who(l10n, next.worker);

  /// The name of [worker], or that nobody does it yet; null in a business of one person.
  String? _who(AppLocalizations l10n, String? worker) {
    if (!known || !several) return null;
    return worker == null ? l10n.projectsNobodyYet : nameOf(worker);
  }

  /// Whether [entry] is an event whose state and person can be changed here.
  bool follows(ProjectEntry entry) => known && entry.kind == ProjectKind.event;

  /// Whether [entry] can be given to somebody: it is an open event, and there is a choice.
  bool assignable(ProjectEntry entry) => follows(entry) && !entry.done && (several || entry.worker == null);
}

/// The [ProjectPeopleShown] of [project] of [book], watched by [ref].
ProjectPeopleShown watchProjectPeople(WidgetRef ref, AppLocalizations l10n, ProjectBook book, Project project) {
  final members = ref.watch(projectPeopleProvider).members;
  final several = projectWorkers(members.value).length > 1;
  final entries = book.entriesOf(project.id);
  final works = entries.any((e) => e.timed && e.worker != null);
  final joins = entries.any((e) => e.kind == ProjectKind.partner && e.worker != null);
  final read = ref.watch(memberNamesProvider).shownRead(keep: ref.watch(keepsShownPeopleProvider));
  final names = read.value;
  final lead = project.lead;
  // #4414 kept: the page's banner says that names are missing, with its retry
  final unnamed = read.hasError && (lead != null || joins || works && several);
  // #4414 kept: said by the same banner; without the members nobody knows whether there is somebody else to name
  final uncounted = works && members.hasError && !members.hasValue;
  return ProjectPeopleShown(
    names: names ?? const {}, // empty-ok: names that could not be read are said to be missing
    leadName: lead == null || names == null ? null : customerNameText(l10n, names[lead]),
    several: several,
    known: book.knowsTeam,
    failed: unnamed || uncounted,
  );
}
