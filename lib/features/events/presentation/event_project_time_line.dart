// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The line of the time a member recorded on a project, as whoever decides reads it.
import '../../../core/i18n/app_format.dart';
import '../../../core/l10n/project_time_labels.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/project_time_request_from_json.dart';
import '../domain/workspace_event.dart';
import 'event_person_name.dart';

/// Who worked how long on which project, on which day, and what they did; no rate and no customer, the [event] has none.
/// Without the [format] of the page the day is written as the record holds it.
String projectTimeLine(AppLocalizations l10n, WorkspaceEvent event, Map<String, String> names, AppFormat? format) {
  final asked = ProjectTimeRequest.fromJson(event.payload), day = DateTime.tryParse(asked.day);
  return l10n.eventProjectTimeLine(
    eventPersonName(l10n, names, event.subjectMemberId),
    projectTimeText(l10n, format ?? AppFormat.fallback, asked.minutes),
    asked.project,
    format == null || day == null ? asked.day : format.date(day),
    asked.words,
  );
}
