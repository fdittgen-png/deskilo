// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 -- one design language across the app: a page is built from the kit (lib/core/ui), not from its own bar,
// buttons, spinners, tabs and spacing. Each count below is what the app holds today outside the kit; it only falls.
// A fall lowers its ceiling in the same change (the measured number is printed), and a slice of #4795 lowers the
// ones it closes. At the end of #4795 they are all 0, but the last.
//
//   * a floating action button: the page's main action is `pageBarAction`, filled and worded in its bar;
//   * a page's raw `appBar: AppBar(` in a file that never calls the kit's page bar: a page's bar is `pageBar`
//     (`untitledPageBar` for a page with no name of its own to show), a record pane's header the kit's (the shell's own bars and Me's are the chrome itself, outside this count);
//   * a `PopupMenuButton` outside an editor's toolbar: a page's menu is `PageMoreMenu`, a row's `RowMenu`;
//   * a raw `CircularProgressIndicator`: a read waits in `AsyncReadBody` / `LoadingView`, a button in flight is the
//     kit's busy action;
//   * a raw `TabBar(`: tabs are `AppTabBar`;
//   * a numeric `EdgeInsets` in presentation code: spacing is `AppSpacing`;
//   * a screen whose body is a `ListView` of `ListTile`s with none of the kit's page shapes (`RecordsTable`,
//     `ListDetailScaffold`, `SectionedPage`, `DashboardGrid`, `LongTaskPage`).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// The ceilings, measured on 10 Dec 2026 (#4795 slice 1) by the rules below. Only fall. (They differ from the
/// estimates in #4795's plan where a rule counts more than the page files the plan listed: the raw bar counts every
/// Scaffold of a full-screen dialog too, the insets every presentation file.)
const _ceilings = <String, int>{
  'floatingActionButton': 0, // #5216: the timetable's Add is a footer; slice 4: the handling units; slice 6: the library, the levels, the app availability and the accessories; slice 8: the till's reasons, categories and layout; slice 3: the money master lists, the questions and the roles of the space; part 2: the privacy records, the sites, the units and the tax references; slice 10: the passes and memberships catalogue
  'rawAppBar': 2, // #5540: Me's pages and the messenger's have the head of MePage (6 -> 2); #5153: the message search page, deleted; #4794: the timetable, the classes and what I hold; slice 10 part 9: the invoice (its header beside the list, its page and its wait), the personal information, my payment terms, the desk's new booking, the reference link, the organisation overview, the consent, the till's day report, the report editor and its template, the kiosk gate and the member page (a page with no name of its own takes untitledPageBar); part 8: the invoices, the register, the purchase orders and their record, the purchases, the suppliers and their record, the customer, the account activity, the chart of accounts, the use catalogue, the level canvas, the deployment, my finances, the businesses summary, the privacy request, the VAT declarations, the accounting sign-in return and the BI page; part 7: the onboarding, the roles, the features, the profile's server and developer pages, the till, the services, the exports, the status, the help and the messenger; slice 6: the settings and the wording; slice 1: the stock shell and the desk booking pane; slice 8: the till's back office; slice 2: the quotes, orders, their editors and the members; slice 3: the money master lists; part 2: the privacy records, the kiosks and the customer links
  'popupMenuButton': 1, // #5540: Me's and the messenger's menus are the kit's (3 -> 1); Me's sort, group, stars and row menus open in Me's peek (kit/me_menu.dart); slice 10 remainder: the report designer's toolbar menus, the choices anchored to their control (the views, the levels, the sort, the attach, the filters, the export, the tag's retire reason) take the kit's ChoiceMenuButton, the library's and the guides' rows their RowMenu; Me's and the directory's stay with #4794; slice 10 part 9: the till drawer's doors are its More; slice 2: the invoices' page menus (PageMoreMenu), their row and selection menus (RowMenu), the sort (a menu at its control)
  'rawProgress': 0, // the resource agenda waits with the kit's LoadingView; slice 10: every read waits in LoadingView, every action in flight shows the kit's ProgressMark
  'rawTabBar': 0, // slice 6: the diagnostics, the chart of accounts, the cycle counts and the member record
  'numericEdgeInsets': 8, // the mark of a test business is one widget of the kit; Me's and the messenger's pages name only the sides that have a room; the card about joining a business gave way to Me's list on MeSpace; #4794: the timetable board's card; slice 10 remainder: the hairlines take AppSpacing.xxs, the steps without a spacing token a named KitMetrics value, a zero side EdgeInsets.only or .zero; Me's, the directory's and the studio's stay with #4794; slice 10 part 9: the invoicing and money sheets, the purchases, the suppliers, the status, the process cards and overview, the reference picker, the note composer, the kiosk, the assistants' consent card, the member page, the profile's developer, formats and server check, the BI page, the setup launch, the features filter and the theme's chips; slice 4: the item groups; slice 2: the quote editor; #4994's line form and the resource agenda took AppSpacing
  'tileListScreen': 0, // slice 10 remainder 7: the repartition wizard is a long task; #4795: the calendar's month and the alerts' decisions and filters stand beside their day and their feed at the desk; the deployment a sectioned page, the new-instance wizard on the wizard's standard, the editor's levels a records table; the members' list filters by party in its own list; slice 10 remainder 6: the trace and the account activity are records tables, the roles on a phone, an engagement, the setup guide and the task wizard sectioned pages; slice 10 remainder 5: the workspace requests, the pending decisions, the message search, the recorded payments, the purchase approvals and the guest passes are records tables, the server a sectioned page; slice 10 remainder: the consent, the linked accounts, the template's details, the recorder and the profiles are sectioned pages; slice 10 part 5: the recorder's and the guide's switches are the kit's rows; slice 7 part 2: whose calendar and Add a guide are choice menus; slice 6: the validation rules, the accessories, the setup launch and the wording; slice 3: the questions and the roles of the space; part 2: the kiosks, the customer links, the sites and the tax references
};

/// The chrome itself: the shell's bars and Me's, outside the raw-bar count.
bool _chrome(String path) =>
    path.startsWith('lib/app/shell/') ||
    path.startsWith('lib/features/me/presentation/');

/// An editor's toolbar keeps its menus (the report designer, a level's background, the overview's layout).
bool _editor(String path) =>
    path.contains('/editor/') ||
    path.contains('report_designer') ||
    path.contains('report_editor') ||
    path.contains('level_background') ||
    path.contains('overview_layout');

String _norm(String path) => path.replaceAll(Platform.pathSeparator, '/');

/// The hand-written app code outside the kit, with its text.
Iterable<(String, String)> _sources() sync* {
  for (final f in handWrittenDartFilesIn(const ['lib/app', 'lib/features'])) {
    yield (_norm(f.path), f.readAsStringSync());
  }
}

int _count(RegExp pattern, bool Function(String path) where) => [
  for (final (path, text) in _sources())
    if (where(path)) pattern.allMatches(text).length,
].fold(0, (a, b) => a + b);

/// The kit's page bars: titled by words, by words and a number, or by nothing of the page's own.
final _kitBar = RegExp(r'\b(?:pageBar|titledPageBar|untitledPageBar)\(');

final _numericInsets = RegExp(
  r'EdgeInsets(?:Directional)?\.(?:all|symmetric|only|fromLTRB|fromSTEB)\(([^()]*)\)',
);
final _digit = RegExp(r'(?<![\w.])\d+(?:\.\d+)?(?![\w])');

/// What the app holds of each count today.
Map<String, int> measure() => {
  'floatingActionButton': _count(
    RegExp(r'\bFloatingActionButton\b'),
    (_) => true,
  ),
  'rawAppBar': [
    for (final (path, text) in _sources())
      if (!_chrome(path) &&
          RegExp(r'appBar:\s*AppBar\(').hasMatch(text) &&
          !_kitBar.hasMatch(text))
        path,
  ].length,
  'popupMenuButton': _count(
    RegExp(r'\bPopupMenuButton\b'),
    (path) => !_editor(path),
  ),
  'rawProgress': _count(RegExp(r'\bCircularProgressIndicator\('), (_) => true),
  'rawTabBar': _count(RegExp(r'(?<![\w.])TabBar\('), (_) => true),
  'numericEdgeInsets': [
    for (final (path, text) in _sources())
      if (path.contains('/presentation/') || path.startsWith('lib/app/'))
        for (final m in _numericInsets.allMatches(text))
          if (_digit.hasMatch(
            m
                .group(1)!
                .replaceAll(RegExp(r'(AppSpacing|MeSpace|MeLayout)\.\w+'), ''),
          ))
            m,
  ].length,
  'tileListScreen': [
    for (final (path, text) in _sources())
      if (path.contains('/presentation/screens/') &&
          text.contains('ListView') &&
          text.contains('ListTile(') &&
          !RegExp(
            r'\b(RecordsTable|ListDetailScaffold|SectionedPage|DashboardGrid|LongTaskPage)\b',
          ).hasMatch(text))
        path,
  ].length,
};

void main() {
  test('each count of a page built outside the kit only falls (#4795)', () {
    final now = measure();
    final moved = [
      for (final MapEntry(:key, :value) in _ceilings.entries)
        if (now[key] != value) '$key: ${now[key]} (ceiling $value)',
    ];
    expect(
      moved,
      isEmpty,
      reason:
          'one grew: build it from the kit (pageBar, pageBarAction, PageMoreMenu, RowMenu, AsyncReadBody, AppTabBar, '
          'AppSpacing, RecordsTable); or one fell: lower its ceiling to the number printed.\n${moved.join('\n')}',
    );
  });

  test('the counts see what they count', () {
    final insets = _numericInsets.firstMatch('padding: EdgeInsets.all(12)')!;
    expect(_digit.hasMatch(insets.group(1)!), isTrue);
    final kit = _numericInsets.firstMatch(
      'padding: EdgeInsets.all(AppSpacing.md)',
    )!;
    expect(
      _digit.hasMatch(kit.group(1)!.replaceAll(RegExp(r'AppSpacing\.\w+'), '')),
      isFalse,
    );
    expect(
      RegExp(r'appBar:\s*AppBar\(').hasMatch('appBar: SliverAppBar('),
      isFalse,
    );
    expect(
      RegExp(r'appBar:\s*AppBar\(').hasMatch('appBar: AppBar(title: t)'),
      isTrue,
    );
    expect(_chrome('lib/app/shell/desk_frame.dart'), isTrue);
    expect(
      _editor('lib/features/money/presentation/report_designer/canvas.dart'),
      isTrue,
    );
  });
}
