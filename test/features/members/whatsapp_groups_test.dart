// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The WhatsApp groups where people meet them: above the directory, and on the page behind the QR code.
import 'package:deskilo/core/ui/kit/page_more_menu.dart';
import 'package:deskilo/features/members/domain/whatsapp_group.dart';
import 'package:deskilo/features/members/domain/whatsapp_group_address.dart';
import 'package:deskilo/features/members/presentation/screens/whatsapp_group_page.dart';
import 'package:deskilo/features/members/presentation/widgets/my_whatsapp_groups.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/whatsapp_groups.dart';

void main() {
  testWidgets('each person sees the groups meant for them, and joining copies nothing', (tester) async {
    final copied = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add(call.arguments);
      return null;
    });
    final opened = <Uri>[];
    for (final (who, names) in [
      ('student', {'Everyone', 'Yoga'}),
      ('teacher', {'Everyone', 'Yoga'}),
      ('admin', {'Everyone', 'Team'}),
      ('guest', <String>{}),
    ]) {
      await pump(tester, MyWhatsappGroups(key: ValueKey(who), workspaceId: 'ws'), groupsFor(who), opened: opened);
      for (final name in ['Everyone', 'Yoga', 'Team']) {
        expect(find.text(name), names.contains(name) ? findsOneWidget : findsNothing, reason: '$who, $name');
      }
    }
    await pump(tester, const MyWhatsappGroups(workspaceId: 'ws'), groupsFor('student'), opened: opened);
    await tester.tap(find.text('Yoga'));
    await tester.pumpAndSettle();
    expect(opened, hasLength(1));
    expect(copied, isEmpty);
  });

  testWidgets('one group shows no more than before, and its name', (tester) async {
    await pump(tester, const MyWhatsappGroups(workspaceId: 'ws'), groupsFor('student', groups: [everybody]));
    expect(find.byType(ListTile), findsOneWidget);
    expect(find.text('Open WhatsApp group'), findsOneWidget);
    expect(find.text('Everyone'), findsOneWidget);
    expect(find.text('News'), findsNothing);
  });

  testWidgets('a group one is in stands smaller, and that can be taken back', (tester) async {
    await pump(tester, const MyWhatsappGroups(workspaceId: 'ws'), groupsFor('student'));
    /// Presses one line of the menu of the first group.
    Future<void> choose(String line) async {
      await tester.tap(find.byType(PageMoreMenu).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(line).last);
      await tester.pumpAndSettle();
    }

    bool small() => tester.widget<ListTile>(find.byKey(const ValueKey('whatsapp-group-all'))).dense ?? false;
    expect(small(), isFalse);
    await choose('I am in');
    expect(find.textContaining('reminded with your name'), findsOneWidget, reason: 'who is reminded later is said before');
    await tester.tap(find.byKey(const ValueKey('whatsapp-group-joined-no')));
    await tester.pumpAndSettle();
    expect(small(), isFalse);
    await choose('I am in');
    await tester.tap(find.byKey(const ValueKey('whatsapp-group-joined-yes')));
    await tester.pumpAndSettle();
    expect(small(), isTrue);
    await choose('I am not in any more');
    expect(small(), isFalse);
    await choose('The link does not work');
    expect(find.text('Thank you, noted.'), findsOneWidget);
  });

  testWidgets('a failed read says so and asks again', (tester) async {
    final groups = _Failing(groupsFor('student'));
    await pump(tester, const MyWhatsappGroups(workspaceId: 'ws'), groups);
    expect(find.text('Everyone'), findsNothing);
    groups.fails = false;
    await tester.tap(find.byKey(const ValueKey('whatsapp-groups-again')));
    await tester.pumpAndSettle();
    expect(find.text('Everyone'), findsOneWidget);
  });

  testWidgets('the page behind the code: the group, one sentence for whom it is not, and another try after a failure', (tester) async {
    const page = WhatsappGroupPage(workspaceId: 'ws', groupId: 'yoga');
    final opened = <Uri>[];
    await pump(tester, page, groupsFor('student'), opened: opened, page: true);
    expect(find.text('Yoga'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('whatsapp-group-open')));
    await tester.pumpAndSettle();
    expect(opened, hasLength(1));

    const sentence = 'This group is not open to you here. Ask the people who run the place.';
    for (final (who, id) in [('admin', 'yoga'), ('guest', 'all'), ('student', 'gone')]) {
      await pump(tester, WhatsappGroupPage(key: ValueKey('$who$id'), workspaceId: 'ws', groupId: id), groupsFor(who), page: true);
      expect(find.text(sentence), findsOneWidget, reason: '$who $id');
      expect(find.byType(FilledButton), findsNothing);
    }

    final failing = _Failing(groupsFor('student'));
    await pump(tester, page, failing, page: true);
    expect(find.text(sentence), findsNothing);
    failing.fails = false;
    await tester.tap(find.byKey(const ValueKey('whatsapp-group-again')));
    await tester.pumpAndSettle();
    expect(find.text('Yoga'), findsOneWidget);
  });

  test('the code holds an address of DesKilo and no link', () {
    final qr = const WhatsappGroupAddress(workspaceId: 'ws', groupId: 'yoga').qr;
    expect(Uri.parse(qr).scheme, 'deskilo');
    expect(qr, isNot(contains('whatsapp.com')));
    expect(qr, isNot(contains('YogaCode1')));
    final read = WhatsappGroupAddress.of(Uri.parse(qr))!;
    expect((read.workspaceId, read.groupId), ('ws', 'yoga'));
    expect(WhatsappGroupAddress.of(Uri.parse('deskilo://join?code=x')), isNull);
  });

  testWidgets('the list and the page fit in five languages, at three widths and with large text', (tester) async {
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.devicePixelRatio = 1;
    for (final (width, scale) in [(390.0, 1.0), (390.0, 2.0), (768.0, 1.0), (1440.0, 1.0)]) {
      tester.view.physicalSize = Size(width, 900);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      for (final locale in AppLocalizations.supportedLocales) {
        await pump(tester, MyWhatsappGroups(key: ValueKey('$locale$width$scale'), workspaceId: 'ws'), groupsFor('student'), locale: locale);
        expect(tester.takeException(), isNull, reason: 'list $locale $width $scale');
        await pump(tester, WhatsappGroupPage(key: ValueKey('p$locale$width$scale'), workspaceId: 'ws', groupId: 'all'), groupsFor('student'), locale: locale, page: true);
        expect(tester.takeException(), isNull, reason: 'page $locale $width $scale');
      }
    }
  });
}

/// Groups whose reads fail while [fails] is on.
class _Failing implements WhatsappGroupRepository {
  _Failing(this._groups);

  final WhatsappGroupRepository _groups;
  bool fails = true;

  @override
  Future<List<MyWhatsappGroup>> mine(String workspaceId) => fails ? Future.error(Exception('no network')) : _groups.mine(workspaceId);

  @override
  Future<OpenedWhatsappGroup> open(String workspaceId, String groupId) =>
      fails ? Future.error(Exception('no network')) : _groups.open(workspaceId, groupId);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
