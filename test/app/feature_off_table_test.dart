// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What goes when ONE function of the business is off, for every function a business can switch: the pages that close and
// where a link to them lands instead, the entries of the menu, the settings cards and what the search no longer finds. It
// is asked for the owner at the desk's window with the new Me, and stands in test/app/fixtures/feature_off_table.golden.
// A function that takes nothing away says so there: "(nothing seen)".
//
// One rule counts from zero: an entry that stays while the page it leads to closes fails the test, by the name of the
// function, the entry and the address. The entry asks what its page asks; the answer is never a line in a list here.
//
// A function that only some countries' businesses have is asked for in the first of _countries that has it.
//
// The app is started once and its business's functions are changed under it. Rewrite the file with
// `UPDATE_FEATURE_OFF_TABLE=1 flutter test test/app/feature_off_table_test.dart`.
import 'dart:io';

import 'package:deskilo/core/demo/data/auth_repository.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_process.dart' show notSelectableIn;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/feature_off_probe.dart';
import '../helpers/router_paths.dart';
import '../helpers/which_me.dart';

/// The table.
const _golden = 'test/app/fixtures/feature_off_table.golden';

/// The page a record found by the search opens, by the source that finds it; null for a source that opens no page of its
/// own. A new source is named here before the test passes.
const _recordPages = <String, String?>{
  'members': '/member/p1',
  'invoices': '/invoices/p1',
  // the page of the customers; [_leads] says where one is found who was only invoiced
  'customers': '/money/customers',
  'suppliers': '/money/suppliers/p1',
  'quote': '/money/quotes/p1',
  'order': '/money/orders/p1',
  'purchase-order': '/money/purchase-orders',
  'item': '/stock/items/p1',
  'project': '/money/projects/p1',
  'places': '/plan',
  'bookings': '/res/p1',
  // a section of the guide, which no function closes
  'guide': '/help',
  // a value and a function open their task over the page
  'settings': null,
  'functions': null,
};

/// Addresses that show no page of their own but hand the person on to where the thing is kept, with every place they may
/// hand them on to.
const _handsOn = <String, Set<String>>{
  // the notices are read in the calendar where it holds them, and among the messages otherwise
  '/events': {'/calendar', '/messages'},
};

/// What one country's business is offered with every function on, and where each page and each offered address lands.
typedef _AllOn = ({Offered offered, Map<String, String> landings});

/// The countries that are tried until one offers a function: the fixture's own first.
const _countries = ['DE', 'FR', 'IT', 'ES', 'BE', 'CH', 'GB', 'US'];

/// The first country whose businesses can switch [f], or null when none can.
String? _countryOf(WorkspaceFeature f) {
  final all = featureManifest.keys.toSet();
  for (final c in _countries) {
    if (!notSelectableIn(c, all).containsKey(f) && effectiveFeatures(all, country: c).contains(f)) return c;
  }
  return null;
}

/// The page each entry of [offered] leads to while the functions [on] work, by the entry's name; an entry that opens no
/// page is left out.
Map<String, String> _leads(Offered offered, Set<WorkspaceFeature> on) => {
  for (final (kind, entries) in [('menu', offered.menu), ('settings', offered.settings), ('search', offered.search)])
    for (final MapEntry(:key, :value) in entries.entries)
      if (value != null) '$kind $key': Uri.parse(value).path,
  for (final s in offered.sources)
    'search the records of $s': ?(s == 'customers' && !on.contains(WorkspaceFeature.billingCustomers)
        ? '/invoices/customer/p1'
        : _recordPages[s]),
};

/// The lines about one kind of entry: what [now] lacks of [on], and what it opens at another address.
List<String> _goneLines(String kind, OfferedEntries on, OfferedEntries now) => [
  for (final key in on.keys)
    if (!now.containsKey(key)) '  $kind goes: $key',
  for (final MapEntry(:key, value: address) in now.entries)
    if (!on.containsKey(key)) '  $kind comes: $key' else if (on[key] != address) '  $kind changes: $key -> $address',
];

/// The [lines] of the table, each behind the name of its function, so that a difference says which function it is about.
Set<String> _byFunction(List<String> lines) {
  var function = '';
  return {
    for (final line in lines)
      if (line.startsWith(' ')) '$function${line.substring(1)}' else if (line.isNotEmpty) function = line,
  };
}

void main() {
  testWidgets('one function off: what goes, and no entry leads to a page that closed', (tester) async {
    tester.view
      ..physicalSize = const Size(1440, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final workspace = FakeWorkspaceRepository.withWorkspace();
    workspace.myMember = workspace.myMember.copyWith(isAdmin: true, isOwner: true);
    final app = await bootRouter(tester, me: newMe(), auth: FakeAuthRepository.signedIn(), workspace: workspace);
    final paths = registeredRoutePaths(app.router.configuration.routes).toSet().toList()..sort();
    expect(
      _recordPages.values.nonNulls.where((r) => !paths.map(concreteRoute).contains(r)),
      isEmpty,
      reason: 'not a page',
    );
    // a page that no function closes and that reads little
    app.router.go('/workspace-code');
    await tester.pumpAndSettle();
    final probe = await FeatureOffProbe.over(tester, app, workspace);
    final all = featureManifest.keys.toSet();
    final allOn = <String, _AllOn>{};

    Future<Map<String, String>> landings() async => {for (final p in paths) p: await probe.landingOf(concreteRoute(p))};

    final lines = <String>[], dead = <String>[];
    for (final f in WorkspaceFeature.values.where(featureManifest.containsKey)) {
      lines.add('${f.name}:');
      final country = _countryOf(f);
      if (country == null) {
        lines.add('  (no business switches it)');
        continue;
      }
      if (!allOn.containsKey(country)) {
        await probe.switchTo(all, country: country);
        // the first look opens and closes the windows behind the entries, the second one counts
        await probe.read();
        final offered = await probe.read();
        allOn[country] = (
          offered: offered,
          landings: {
            ...await landings(),
            for (final path in _leads(offered, effectiveFeatures(all, country: country)).values)
              path: await probe.landingOf(path),
          },
        );
      }
      final on = allOn[country]!;
      final off = {...all}..remove(f);
      await probe.switchTo(off, country: country);
      final offered = await probe.read();
      final now = await landings();
      final gone = [
        for (final p in paths)
          if (now[p] != on.landings[p])
            if (now[p] == concreteRoute(p)) '  page opens: $p' else '  page closes: $p -> ${now[p]}',
        ..._goneLines('menu', on.offered.menu, offered.menu),
        ..._goneLines('settings', on.offered.settings, offered.settings),
        ..._goneLines('search', on.offered.search, offered.search),
        for (final s in on.offered.sources.difference(offered.sources)) '  search goes: the records of $s',
      ];
      lines.addAll(gone.isEmpty ? ['  (nothing seen)'] : gone);

      // The rule: what is still offered opens its page, or leads where it led with everything on.
      for (final MapEntry(key: entry, value: path) in _leads(
        offered,
        effectiveFeatures(off, country: country),
      ).entries) {
        final lands = await probe.landingOf(path);
        if (lands == path || lands == on.landings[path] || (_handsOn[path]?.contains(lands) ?? false)) continue;
        dead.add('${f.name}: $entry leads to $path, which lands on $lands');
      }
    }
    final text = '${lines.join('\n')}\n';
    final file = File(_golden);
    if (Platform.environment['UPDATE_FEATURE_OFF_TABLE'] == '1') {
      file.writeAsStringSync(text);
    }
    final named = {for (final on in allOn.values) ...on.offered.sources};
    expect(named.where((s) => !_recordPages.containsKey(s)), isEmpty, reason: 'name the page of a new search source');
    expect(dead, isEmpty, reason: 'an entry stays while its page closes: give it the gate of the page');

    final was = _byFunction(file.readAsLinesSync()), now = _byFunction(lines);
    expect(
      [
        for (final line in was.difference(now)) 'no longer: $line',
        for (final line in now.difference(was)) 'new: $line',
      ],
      isEmpty,
      reason: 'what goes with a function changed; when that is meant, rewrite the table (see the top of this file)',
    );
  });
}
