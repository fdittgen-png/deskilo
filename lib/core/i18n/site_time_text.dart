// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a page of the person says what time it is at a business that keeps another clock: the same words in the calendar and
// in the list of classes.
import '../../l10n/app_localizations.dart';
import '../time/site_time.dart';
import 'app_format.dart';

/// The hours from [at] to [until] on the clock of [timezone], with the place it is named after ("1:00 PM – 9:00 PM in New
/// York"); null where that clock shows what the person's own does.
String? siteTimeText(AppLocalizations l10n, AppFormat format, DateTime at, DateTime? until, String? timezone) {
  final site = siteTimeOf(at, until, timezone);
  if (site == null) return null;
  final to = site.until;
  final times = to == null ? format.time(site.from) : '${format.time(site.from)} – ${format.time(to)}';
  return l10n.meCalendarSiteTime(times, site.place);
}
