// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the work of a project, or a member's own time, is narrowed by, and how a page keeps it in its address. The days are
// written out also for "this week", so a link opened a week later still shows the work it was sent for.
import 'project.dart';
import 'project_dates.dart' show projectDay;

/// The days a list is narrowed to, `yyyy-mm-dd` and both included; null at an end leaves that end open.
class ProjectWorkPeriod {
  const ProjectWorkPeriod({this.from, this.to});

  /// The seven days that begin on [first].
  factory ProjectWorkPeriod.weekFrom(DateTime first) => ProjectWorkPeriod(
    from: projectDay(first),
    to: projectDay(DateTime(first.year, first.month, first.day + 6)),
  );

  /// The period an address names. A value that is no day is left out, and days that end before they begin are none.
  factory ProjectWorkPeriod.read(String? Function(String key) valueOf) {
    final from = _day(valueOf(fromKey)), to = _day(valueOf(toKey));
    return from != null && to != null && to.compareTo(from) < 0
        ? const ProjectWorkPeriod()
        : ProjectWorkPeriod(from: from, to: to);
  }

  /// The names of its two ends in an address.
  static const fromKey = 'from', toKey = 'to';

  final String? from, to;

  /// It names at least one end.
  bool get set => from != null || to != null;

  /// Whether [day], `yyyy-mm-dd`, lies in it.
  bool holds(String day) =>
      (from == null || day.compareTo(from!) >= 0) && (to == null || day.compareTo(to!) <= 0);

  /// What an address holds of it; null takes a value out.
  Map<String, String?> get query => {fromKey: from, toKey: to};

  static final _written = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  /// [text] when it is a day of the calendar, else null.
  static String? _day(String? text) {
    if (text == null || !_written.hasMatch(text)) return null;
    final read = DateTime.tryParse(text);
    // 31 February reads as a day in March: it is no day a person chose
    return read != null && projectDay(read) == text ? text : null;
  }

  @override
  bool operator ==(Object other) => other is ProjectWorkPeriod && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);
}

/// What the work of one project is narrowed by. A choice that is null keeps everything.
class ProjectWorkFilter {
  const ProjectWorkFilter({
    this.period = const ProjectWorkPeriod(),
    this.person,
    this.milestone,
    this.kind,
    this.state,
  });

  /// The filter an address names; a kind or a state this app does not offer is left out.
  factory ProjectWorkFilter.read(String? Function(String key) valueOf) {
    final kind = valueOf(kindKey), state = valueOf(stateKey);
    return ProjectWorkFilter(
      period: ProjectWorkPeriod.read(valueOf),
      person: _named(valueOf(personKey)),
      milestone: _named(valueOf(milestoneKey)),
      kind: kinds.where((k) => k.name == kind).firstOrNull,
      state: states.where((s) => s.wire == state).firstOrNull,
    );
  }

  /// The names of the choices in an address, beside the ends of the [period].
  static const personKey = 'person', milestoneKey = 'milestone', kindKey = 'kind', stateKey = 'state';

  /// The kinds of work that can be asked for, in the order offered.
  static const kinds = [ProjectKind.time, ProjectKind.sale, ProjectKind.purchase, ProjectKind.event];

  /// The states that can be asked for, in the order of the way to an invoice.
  static const states = [
    ProjectEntryState.ready,
    ProjectEntryState.inReview,
    ProjectEntryState.invoiced,
    ProjectEntryState.notBillable,
  ];

  final ProjectWorkPeriod period;

  /// The id of the member or the supplier who does the work.
  final String? person;

  /// The id of the milestone the work is for.
  final String? milestone;
  final ProjectKind? kind;
  final ProjectEntryState? state;

  /// How many choices narrow the list; a period is one, whatever ends it has.
  int get count =>
      (period.set ? 1 : 0) + [person, milestone, kind, state].nonNulls.length;

  /// Whether [entry] is kept.
  bool keeps(ProjectEntry entry) =>
      period.holds(entry.day) &&
      (person == null || entry.worker == person || entry.supplier == person) &&
      (milestone == null || entry.milestone == milestone) &&
      (kind == null || entry.kind == kind) &&
      (state == null || entry.state == state);

  /// What an address holds of it; null takes a value out.
  Map<String, String?> get query => {
    ...period.query,
    personKey: person,
    milestoneKey: milestone,
    kindKey: kind?.name,
    stateKey: state?.wire,
  };

  /// This filter over other days.
  ProjectWorkFilter within(ProjectWorkPeriod period) =>
      ProjectWorkFilter(period: period, person: person, milestone: milestone, kind: kind, state: state);

  /// This filter for the work of [person], or of everybody.
  ProjectWorkFilter by(String? person) =>
      ProjectWorkFilter(period: period, person: person, milestone: milestone, kind: kind, state: state);

  /// This filter for the work of [milestone], or of all.
  ProjectWorkFilter forMilestone(String? milestone) =>
      ProjectWorkFilter(period: period, person: person, milestone: milestone, kind: kind, state: state);

  /// This filter for the [kind], or for all.
  ProjectWorkFilter ofKind(ProjectKind? kind) =>
      ProjectWorkFilter(period: period, person: person, milestone: milestone, kind: kind, state: state);

  /// This filter for the [state], or for all.
  ProjectWorkFilter inState(ProjectEntryState? state) =>
      ProjectWorkFilter(period: period, person: person, milestone: milestone, kind: kind, state: state);

  /// [text] unless it is empty.
  static String? _named(String? text) => text == null || text.trim().isEmpty ? null : text;
}
