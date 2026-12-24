// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a recording and a guide know about the pages of the app, asked in one
// place. The rows are the coverage manifest's; which page a surface is on and
// which control an action is done with is said by the feature that owns them,
// and read here from the app's list of all.
import 'package:deskilo_task_recording/action_catalogue.dart';
import 'package:deskilo_task_recording/page_catalogue.dart';
import 'package:deskilo_task_recording/task_guide.dart' show GuideStep;

import '../../../app/recorder_actions.dart' show recorderRegistry;
import 'coverage_manifest.dart';
import 'safe_payload.dart' show meTabField;

/// Me's tabs a guide can name, each with the message key of its name: Me is
/// one route, so they have no row of their own in the manifest.
const Map<String, String> _meTabs = {
  '/me?tab=home': 'meTabHome',
  '/me?tab=discover': 'meTabDiscover',
  '/me?tab=messages': 'messagesTitle',
  '/me?tab=me': 'meGroupProfile',
};

/// The catalogue of this app.
final AppPageCatalogue pageCatalogue = AppPageCatalogue(
  rows: routeCoverage,
  tabs: _meTabs,
  registry: recorderRegistry,
);

/// Whether [page] is one a recording and a guide may name: the question the
/// registry asks, which is a constant and so needs a function by name.
bool isCataloguePage(String page) => pageCatalogue.holds(page);

/// The pages a guide can stand on, and what is known of each. The recording
/// package asks it what a guide may name; the rest is what the app shows.
class AppPageCatalogue implements PageCatalogue {
  /// A catalogue of [rows] and of the [tabs] of a page that is one route (by
  /// address, with the message key of their name); [registry] says where the
  /// surfaces are and how the actions are done.
  AppPageCatalogue({
    required List<RouteCoverage> rows,
    required this._tabs,
    required this._registry,
  }) : _rows = {for (final row in rows) row.route: row};

  final Map<String, RouteCoverage> _rows;
  final Map<String, String> _tabs;
  final ActionRegistry _registry;

  /// Every page a guide can stand on.
  Iterable<String> get pages => _rows.keys.followedBy(_tabs.keys);

  /// Whether a guide can stand on [page]: a pattern the router registers
  /// ("/money/quotes/:id") or one of the tabs. The pattern is the whole rule:
  /// an address with an id in it, a query or an external link is not among
  /// them, so it can never be written down.
  @override
  bool holds(String page) => _rows.containsKey(page) || _tabs.containsKey(page);

  /// [pattern], as the router matched it, when it names a page of the app.
  @override
  String? pageOf(String? pattern) =>
      pattern != null && holds(pattern) ? pattern : null;

  /// The page a recorded opening of [target] led to. Me is one route: which of
  /// its tabs it was stands in the [payload].
  @override
  String? pageOpened(String? target, Map<String, String> payload) {
    final tab = '/me?tab=${payload[meTabField]}';
    return target == '/me' && holds(tab) ? tab : pageOf(target);
  }

  /// The message key of what [page] is called: the title the page itself
  /// shows. Null on a page of one record, which is called by its [recordOf],
  /// and on a page whose title is no single message.
  String? titleOf(String page) => _tabs[page] ?? _rows[page]?.title;

  /// What kind of record [page] shows; null on every other page.
  RecordKind? recordOf(String page) =>
      isPagePattern(page) ? _rows[page]?.record : null;

  /// The page that lists the records of the record page [page]: the one the
  /// manifest names, or the nearest registered page above its id. Null for a
  /// kind without a list.
  String? listOf(String page) {
    if (!isPagePattern(page)) return null;
    if (_rows[page]?.list case final list?) return list;
    var above = page.substring(0, page.indexOf('/:'));
    while (above.isNotEmpty) {
      if (_rows.containsKey(above)) return above;
      above = above.substring(0, above.lastIndexOf('/'));
    }
    return null;
  }

  /// The page a guide can open by itself for a step on [page]: the page, or
  /// the list of a record that only the reader can choose.
  String? entryOf(String page) => isPagePattern(page) ? listOf(page) : page;

  /// The page the surface [id] is on; null for a surface of no page.
  @override
  String? pageOfSurface(String? id) => _registry.surface(id)?.page;

  /// The page the action [id] is done on, when its surface names one.
  @override
  String? pageOfAction(String? id) =>
      pageOfSurface(_registry.action(id)?.surface);

  /// The key of the control the reader needs for [step]: the one its action
  /// is done with, else the button its recorded command was started with.
  /// Null when the step happens anywhere (the host then only says it).
  String? controlOf(GuideStep step) {
    final spec = _registry.action(step.action);
    final target = step.target;
    return spec?.control ??
        (target == null ? null : spec?.controlOf?.call(target)) ??
        step.anchor;
  }

  /// The message key of the words that ask a reader to do the action [id];
  /// null for one that is only named.
  String? askOf(String? id) => _registry.action(id)?.ask;
}
