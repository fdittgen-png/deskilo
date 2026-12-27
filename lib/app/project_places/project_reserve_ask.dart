// SPDX-License-Identifier: AGPL-3.0-or-later
//
// That a place is reserved for a project, as the address of the booking page says it.
import '../../core/ids/request_id.dart';
import '../../core/navigation/routes.dart';
import '../../features/projects/domain/project_dates.dart' show projectDay;

/// The project a place is reserved for, and where the person came from.
class ProjectReserveAsk {
  const ProjectReserveAsk._(this.project, this._ask, {required this.fromTime});

  /// A new wish to reserve for [project]. It has a name of its own: the booking page of one before that was answered stays
  /// in its place in the app, and must not be taken for this one.
  ProjectReserveAsk.fresh({required this.project, required this.fromTime}) : _ask = newRequestId();

  final String project, _ask;

  /// Whether the person came from the page Time and goes back there.
  final bool fromTime;

  static const _project = 'project', _from = 'from', _name = 'ask', _time = 'time', _day = 'day';

  /// The wish the address [uri] of the booking page names; null for the page on its own.
  static ProjectReserveAsk? of(Uri uri) => switch (uri.queryParameters) {
    {_project: final String project} when uri.path == Routes.reserve && project.isNotEmpty => ProjectReserveAsk._(
      project,
      uri.queryParameters[_name] ?? '',
      fromTime: uri.queryParameters[_from] == _time,
    ),
    _ => null,
  };

  /// The address of the booking page on [day] for this wish.
  String addressOn(DateTime day) => Uri(
    path: Routes.reserve,
    queryParameters: {_day: projectDay(day), _project: project, if (fromTime) _from: _time, _name: _ask},
  ).toString();

  /// Where the person goes on after it: the work of the project, or the page Time.
  String get back => fromTime ? Routes.memberTime : Routes.moneyProject(project, tab: ProjectTab.work);

  /// Whether [other] is this very wish.
  bool same(ProjectReserveAsk? other) => other != null && other.project == project && other._ask == _ask;
}
