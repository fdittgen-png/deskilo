// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3874 — a route measured for the desk (any measure but `framed`) is a page
// someone has looked at on the desk: a desk guard (a guard of `test/ux` but
// the phones') opens it, or it is named below with the issue that will
// guard it. A measure given without a guard no longer counts as a page
// moved to the desk: the framed count falling was only a number.
//
// The list only shrinks. A route guarded since must leave it (a stale name
// fails), and a new measured route either joins a guard or is named here
// with an issue, never silently.
import 'package:deskilo/app/route_classes.dart';
import 'package:deskilo/core/ui/adaptive/page_measures.dart';
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// Measured routes no desk guard opens yet, each with the issue that will
/// guard it (or why it never draws a page of its own).
const _notGuardedYet = <String, String>{
  '/settings/system-date/:business': '#5755 the page of /settings/system-date for whoever runs the installation; it joins the guards together with it',
  '/settings/system-date': '#5755 one column of fields: system_date_screen_test draws it at 360 with double text; joins the guards when their business is a test one with the date switched on',
  '/moved/:business': '#5721 where a business is that is gone here: the page of /settings/moved with another reading; moved_server_test draws it; joins the guards when their business has moved',
  '/settings/values': '#5436 sections of rows: settings_values_screen_test draws it at 390, 768 and 1440; joins the guards when their business may change single values',
  '/installation/settings': '#5436 the page of /settings/values for the operator, drawn by the same test; the guards sign in nobody who runs the installation',
  '/members/employees': '#3856 the employees and their pay: the walk\'s business keeps none, so the router sends it away; employees_desk_test renders it at 390, 1024 and 1440; joins the guards when that business keeps employees',
  '/members/employees/:id': '#3856 one employee beside the list: employees_desk_test renders it at 390, 1024 and 1440; joins the guards with the list',
  '/money/catalogue': '#4718 a read-only list by kind: use_catalogue_test renders it at phone and desk widths; joins the guards with P2b',
  '/businesses': '#4621 a card per business: businesses_summary_page_test renders it at phone and desk widths',
  '/app-update': '#3726 a notice with one way out, shown only when the installation refuses this app: test/app/app_floor_gate_test.dart draws it; it needs an installation floor above the app to open in a desk guard',
  '/sessions/rooms': '#3630 a list and a sheet: its widget tests render it at desk width, the practitioners at phone width; joins the guards with the sessions guard (S2)',
  '/sessions/products': '#3633 a list and a sheet: session_products_screen_test renders it at desk width and on a phone; joins the guards with the sessions guard (S2)',
  '/sessions/practitioners': '#3630 a list and a sheet: its widget tests render it at phone width, the rooms at desk width; joins the guards with the sessions guard (S2)',
  '/opening-days': '#3631 the closure days of the availability page on their own: opening_days_screen_test renders them at phone and desk widths',
  '/sessions/timetable': '#3631 a list by day and a sheet: its widget tests render it at phone and desk widths; joins the guards with the sessions guard (S7)',
  '/sessions/book': '#3632 a list of classes: session_booking_screen_test renders it at phone and desk widths; joins the guards with the sessions guard (S2)',
  '/money/fee-statements/:supplierId': '#4355 the statement of one supplier: session_fee_statement_test renders it at 390 and 1440, at text scale 1 and 2; joins the guards with the sessions guard',
  '/sessions/roster': '#4691 the day\'s list beside a session\'s people: session_roster_screen_test renders it at phone width and at 1024, 1440 and 1920; joins the guards with the sessions guard',
  '/sessions/my-rooms': '#4354 a list of a week: session_room_hire_test renders it at 390 and 1440; joins the guards with the sessions guard',
  '/sessions/my-fees': '#4355 a page to read: my_session_fees_test renders it at 390 and 1440, at text scale 1 and 2; joins the guards with the sessions guard',
  '/absences/mine': '#5110 a person\'s own time away; a form column; member_absence_test renders it at 390 and 1440',
  '/absences/sessions': '#5110 the sessions without a teacher; a form column; member_absence_test renders it at 390 and 1440',
  '/absences/:absenceId': '#5110 one absence; a form column; member_absence_test renders it at 390 and 1440',
  '/sessions/roster/:sessionId': '#3635 a list of people with their actions: session_roster_screen_test renders it at phone and tablet widths, and beside its day at the desk',
  '/sessions/appointment/client': '#4356 a board with a panel beside it, a form on a phone: appointment_desk_test and session_clients_screen_test render it at phone and desk widths; joins the guards with the sessions guard',
  '/sessions/held': '#3633 a list: session_holdings_screen_test renders it at desk width and on a phone; joins the guards with the sessions guard (S2)',
  '/settings/devices': '#4466 a form: its widget tests measure it at phone and desk widths; joins the guards with the till guard',
  '/money/projects/:id/schedule': '#5073 a chart, a list of it on a phone and a form: project_schedule_screen_test renders it at phone and desk widths, with the phone guards',
  // A record at its address under a guarded list.
  // The purchase orders: guarded by their own leaf.
  // Each had two causes, fixed on two branches (#3946 its Tab order, #3947
  // its names and sizes): to join the guards once measured with both.
  // An address that only redirects: it draws no page.
  '/money/sales': '#3874 redirects to /invoices, draws nothing',
  '/invoicing/standalone/new': '#4165 a composer behind its feature: joins the guards with the payment part',
  '/look': '#5760 the public page of the examples, for somebody without a session: look_page_test draws it on a phone and at the desk; the walk runs signed in',
  '/auth': "#4795 an entry page shown before a session or at the server's change: the walk runs signed in to the Demo, which is sent past it; slice 9b gives it a guard of its own",
  '/server-update': "#4795 an entry page shown before a session or at the server's change: the walk runs signed in to the Demo, which is sent past it; slice 9b gives it a guard of its own",
  '/consent': "#4795 an entry page shown before a session or at the server's change: the walk runs signed in to the Demo, which is sent past it; slice 9b gives it a guard of its own",
  '/server/new-instance/first-start': "#4795 an entry page shown before a session or at the server's change: the walk runs signed in to the Demo, which is sent past it; slice 9b gives it a guard of its own",
  '/onboarding': "#4795 an entry page shown before a session or at the server's change: the walk runs signed in to the Demo, which is sent past it; slice 9b gives it a guard of its own",
};

/// The route patterns the desk guards' [sources] open: every address
/// literal in them, matched to its rule (a query is not part of it).
Set<String> guardedPatterns(Iterable<String> sources) => {
  for (final text in sources)
    for (final m in RegExp(r"'(/[^'\s$]*)'").allMatches(text))
      if (matchRoute(m.group(1)!.split('?').first) case final rule?)
        rule.pattern,
};

/// The measured routes of [rules] no guard opens and [named] does not name.
List<String> unguarded(
  Iterable<RouteRule> rules,
  Set<String> guarded,
  Map<String, String> named,
) => [
  for (final r in rules)
    if (r.measure != PageMeasure.framed &&
        !guarded.contains(r.pattern) &&
        !named.containsKey(r.pattern))
      r.pattern,
];

/// The guards that open pages on the desk: every guard of `test/ux` but
/// the phones' (`pocket_guards_test.dart`), and the lists the desk walk runs
/// on (`walked_routes.dart`, #4077) -- and Me's screens, which
/// me_experience_test renders at 1280 (`me_screens.dart`, #4795 slice 9).
Iterable<String> _deskGuards() => [
  for (final f in filesWithExtension('test/ux', '.dart'))
    if (f.uri.pathSegments.last case final name
        when (name.contains('guard') && name != 'pocket_guards_test.dart') ||
            name == 'walked_routes.dart' ||
            name == 'me_screens.dart')
      f.readAsStringSync(),
];

void main() {
  final guarded = guardedPatterns(_deskGuards());

  test('a planted measured route no guard opens is found; a guarded or '
      'named one is not', () {
    const rules = [
      RouteRule('/a', RouteClass.workspace, measure: PageMeasure.work),
      RouteRule('/b', RouteClass.workspace, measure: PageMeasure.form),
      RouteRule('/c', RouteClass.workspace, measure: PageMeasure.reading),
      RouteRule('/d', RouteClass.workspace),
    ];
    expect(unguarded(rules, {'/b'}, {'/c': '#1 why'}), ['/a']);
  });

  test('every route measured for the desk is guarded, or named with the '
      'issue that will guard it', () {
    expect(
      unguarded(routeRules, guarded, _notGuardedYet),
      isEmpty,
      reason:
          'open it in a desk guard (test/ux/desk_guard_pages_test.dart '
          "_pages), or name it in _notGuardedYet with its issue",
    );
  });

  test('every named route is still a measured route no guard opens: a '
      'route guarded since leaves the list', () {
    final measured = {
      for (final r in routeRules)
        if (r.measure != PageMeasure.framed) r.pattern,
    };
    expect(
      [
        for (final p in _notGuardedYet.keys)
          if (!measured.contains(p) || guarded.contains(p)) p,
      ],
      isEmpty,
      reason: 'remove these from _notGuardedYet',
    );
  });

  test('every reason names its issue first', () {
    expect([
      for (final e in _notGuardedYet.entries)
        if (!RegExp(r'^#\d+ \S').hasMatch(e.value)) e.key,
    ], isEmpty);
  });
}
