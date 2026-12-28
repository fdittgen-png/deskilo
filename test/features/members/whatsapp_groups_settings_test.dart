// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The WhatsApp groups in the settings: the list, the form, what a refusal says, and the group older versions of the app show.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/data/server_error.dart' show serverErrorDetails;
import 'package:deskilo/core/ui/kit/page_more_menu.dart';
import 'package:deskilo/features/members/domain/whatsapp_group.dart';
import 'package:deskilo/features/members/domain/whatsapp_group_refusal.dart';
import 'package:deskilo/features/members/presentation/widgets/whatsapp_group_dialogs.dart';
import 'package:deskilo/features/members/presentation/widgets/whatsapp_group_form.dart';
import 'package:deskilo/features/members/presentation/widgets/whatsapp_group_qr.dart';
import 'package:deskilo/features/members/presentation/widgets/whatsapp_groups_settings.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/whatsapp_groups.dart';

const _list = WhatsappGroupsSettings(workspaceId: 'ws');

void main() {
  /// Presses [finder] and waits for what it brings.
  Future<void> press(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Chooses [text] in the choice [key].
  Future<void> choose(WidgetTester tester, String key, String text) async {
    await press(tester, find.byKey(ValueKey(key)));
    await press(tester, find.text(text).last);
  }

  testWidgets('a group is added, with its problems under their fields first', (tester) async {
    final groups = groupsFor('admin', groups: []);
    await pump(tester, _list, groups);
    expect(find.text('No group yet.'), findsOneWidget);
    await press(tester, find.byKey(const ValueKey('whatsapp-group-add')));
    await press(tester, find.byKey(const ValueKey('whatsapp-group-save')));
    expect(find.textContaining('Enter a name'), findsOneWidget);
    expect(find.textContaining('Enter the whole invitation link'), findsOneWidget);
    expect(await groups.all('ws'), isEmpty);

    await tester.enterText(find.byKey(const ValueKey('whatsapp-group-name')), 'Yoga');
    await tester.enterText(find.byKey(const ValueKey('whatsapp-group-link')), 'https://chat.whatsapp.com/YogaCode1');
    await choose(tester, 'whatsapp-group-for', 'The people of a class');
    await choose(tester, 'whatsapp-group-which', 'Yoga Flow');
    await press(tester, find.byKey(const ValueKey('whatsapp-group-save')));
    final saved = (await groups.all('ws')).single;
    expect((saved.name, saved.audience.kind, saved.audience.id), ('Yoga', WhatsappAudienceKind.classOf, 'class-1'));
    expect(find.text('The people of a class: Yoga Flow'), findsOneWidget);
    expect(find.text('Reset the link in WhatsApp'), findsNothing);
  });

  testWidgets('a group that becomes restricted brings the advice to reset its link', (tester) async {
    final groups = groupsFor('admin');
    await pump(tester, _list, groups);
    await press(tester, find.byKey(const ValueKey('whatsapp-group-row-all')));
    await choose(tester, 'whatsapp-group-for', 'Certain roles');
    await press(tester, find.byKey(const ValueKey('whatsapp-group-role-admin')));
    await press(tester, find.byKey(const ValueKey('whatsapp-group-save')));
    expect(find.text('Reset the link in WhatsApp'), findsOneWidget);
  });

  testWidgets('two people change one group: the value that moved is named and nothing is overwritten', (tester) async {
    final groups = groupsFor('admin');
    await pump(tester, _list, groups);
    await press(tester, find.byKey(const ValueKey('whatsapp-group-row-all')));
    await groups.save('ws', groupId: 'all', requestId: 'other', seen: {'name': 'Everyone'}, changes: {'name': 'All of us'});
    await tester.enterText(find.byKey(const ValueKey('whatsapp-group-name')), 'Community');
    await press(tester, find.byKey(const ValueKey('whatsapp-group-save')));
    expect(find.textContaining('All of us'), findsWidgets);
    expect((await groups.all('ws')).first.name, 'All of us');
  });

  testWidgets('order, delete after a question, and none for older versions', (tester) async {
    final groups = groupsFor('admin');
    await pump(tester, _list, groups);
    expect(find.textContaining('Shown in older versions'), findsOneWidget);
    await choose(tester, 'whatsapp-older-apps', 'None');
    expect((await groups.all('ws')).any((group) => group.olderApps), isFalse);
    expect(find.textContaining('Shown in older versions'), findsNothing);

    /// Presses a line of the menu of the group [id].
    Future<void> menu(String id, String key) async {
      await press(tester, find.descendant(of: find.byKey(ValueKey('whatsapp-group-row-$id')), matching: find.byType(PageMoreMenu)));
      await press(tester, find.byKey(ValueKey(key)));
    }

    await menu('all', 'whatsapp-group-down-all');
    expect([for (final group in await groups.all('ws')) group.id], ['yoga', 'all', 'team']);
    await menu('yoga', 'whatsapp-group-delete-yoga');
    expect(find.textContaining('printed QR code'), findsOneWidget);
    await press(tester, find.byKey(const ValueKey('whatsapp-group-delete-no')));
    expect(await groups.all('ws'), hasLength(3));
    await menu('yoga', 'whatsapp-group-delete-yoga');
    await press(tester, find.byKey(const ValueKey('whatsapp-group-delete-yes')));
    expect(await groups.all('ws'), hasLength(2));
  });

  testWidgets('the form left without a save changes nothing', (tester) async {
    final groups = groupsFor('admin');
    WhatsappGroupSaved? saved;
    await pump(
      tester,
      Builder(builder: (context) => TextButton(onPressed: () async => saved = await showWhatsappGroupForm(context, workspaceId: 'ws', group: everybody), child: const Text('open'))),
      groups,
    );
    await press(tester, find.text('open'));
    expect(find.byKey(const ValueKey('whatsapp-group-link')), findsOneWidget);
    await press(tester, find.byKey(const ValueKey('whatsapp-group-save')));
    expect(saved, isNull);
    expect((await groups.all('ws')).first.name, 'Everyone');
  });

  testWidgets('the QR code is shown with the name of the group and never with its link', (tester) async {
    await pump(tester, Builder(builder: (context) => TextButton(onPressed: () => showWhatsappGroupQr(context, workspaceId: 'ws', group: everybody), child: const Text('open'))), groupsFor('admin'));
    await press(tester, find.text('open'));
    expect(find.byKey(const ValueKey('whatsapp-group-qr')), findsOneWidget);
    expect(find.text('Everyone'), findsOneWidget);
    expect(find.textContaining('chat.whatsapp.com'), findsNothing);
    await press(tester, find.byKey(const ValueKey('whatsapp-group-qr-close')));
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('the dialogs fit in every language on a phone with large text', (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final locale in AppLocalizations.supportedLocales) {
      for (final open in <Future<void> Function(BuildContext)>[
        showWhatsappLinkAdvice,
        (context) => showWhatsappGroupQr(context, workspaceId: 'ws', group: everybody),
        (context) => askWhatsappGroupDeletion(context, 'Everyone who comes on Tuesday evening'),
      ]) {
        await pump(tester, Builder(builder: (context) => TextButton(onPressed: () => open(context), child: const Text('open'))), groupsFor('admin'), locale: locale);
        await press(tester, find.text('open'));
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '$locale');
      }
    }
  });

  testWidgets('somebody without the right is told so', (tester) async {
    await pump(tester, _list, groupsFor('student'));
    expect(find.text('You may not change the WhatsApp groups here.'), findsOneWidget);
    expect(find.byKey(const ValueKey('whatsapp-group-add')), findsNothing);
  });

  test('every refusal of the server has its own words, by its detail', () {
    WhatsappGroupProblem? of(PostgrestException e) => WhatsappGroupRefused.of(e.code, serverErrorDetails(e))?.problem;
    PostgrestException refusal(String code, [String? detail]) => PostgrestException(message: 'refused', code: code, details: detail);
    expect(of(refusal(DkCode.dkx02, 'whatsapp_link_malformed')), WhatsappGroupProblem.link);
    expect(of(refusal(DkCode.dkx02, 'whatsapp_group_unknown')), WhatsappGroupProblem.unknownGroup);
    expect(of(refusal(DkCode.dkx02, 'audience_unknown')), WhatsappGroupProblem.audience);
    expect(of(refusal(DkCode.dkx02, 'name_malformed')), WhatsappGroupProblem.name);
    expect(of(refusal(DkCode.dkx02, 'something_new')), WhatsappGroupProblem.other);
    expect(of(refusal(DkCode.dkn01)), WhatsappGroupProblem.notAllowed);
    expect(of(refusal(DkCode.dk409, '{"reason": "changed_meanwhile"}')), WhatsappGroupProblem.listChanged);
    expect(of(refusal(PgCode.uniqueViolation)), isNull);
  });

  testWidgets('the list and the form fit in five languages, at three widths and with large text', (tester) async {
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.devicePixelRatio = 1;
    for (final (width, scale) in [(390.0, 1.0), (390.0, 2.0), (768.0, 1.0), (1440.0, 1.0)]) {
      tester.view.physicalSize = Size(width, 900);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      for (final locale in AppLocalizations.supportedLocales) {
        await pump(tester, WhatsappGroupsSettings(key: ValueKey('$locale$width$scale'), workspaceId: 'ws'), groupsFor('admin'), locale: locale);
        await press(tester, find.byKey(const ValueKey('whatsapp-group-row-yoga')));
        expect(find.byKey(const ValueKey('whatsapp-group-save')), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '$locale $width $scale');
      }
    }
  });
}
