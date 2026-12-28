// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Three WhatsApp groups, and a page over them.
import 'package:deskilo/app/realtime_invalidations.dart';
import 'package:deskilo/core/links/link_launcher.dart';
import 'package:deskilo/core/realtime/realtime_wiring.dart';
import 'package:deskilo/features/members/data/in_memory_whatsapp_groups.dart';
import 'package:deskilo/features/members/domain/whatsapp_group.dart';
import 'package:deskilo/features/members/providers/whatsapp_group_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

const everybody = ManagedWhatsappGroup(id: 'all', name: 'Everyone', link: 'https://chat.whatsapp.com/EveryCode1', purpose: 'News', olderApps: true);
const yoga = ManagedWhatsappGroup(
  id: 'yoga',
  name: 'Yoga',
  link: 'https://chat.whatsapp.com/YogaCode1',
  audience: WhatsappAudience(WhatsappAudienceKind.classOf, id: 'class-1'),
);
const team = ManagedWhatsappGroup(
  id: 'team',
  name: 'Team',
  link: 'https://chat.whatsapp.com/TeamCode1',
  audience: WhatsappAudience(WhatsappAudienceKind.roles, roles: ['admin']),
);

/// The groups as [who] is given them: a member of the class, its teacher, the administrator, or a guest.
InMemoryWhatsappGroups groupsFor(
  String who, {
  List<ManagedWhatsappGroup> groups = const [everybody, yoga, team],
  Map<String, String> tied = const {},
  List<WhatsappLeaver> leavers = const [],
  Future<Map<String, String>> Function(String conversationId, List<String> messageIds)? words,
}) => InMemoryWhatsappGroups(
  groups,
  tied: tied,
  leavers: leavers,
  words: words,
  me: () => who == 'guest' ? null : who,
  isMeant: (audience) => switch (audience.kind) {
    WhatsappAudienceKind.everybody => true,
    WhatsappAudienceKind.classOf => who == 'student' || who == 'teacher',
    WhatsappAudienceKind.roles => who == 'admin',
    _ => false,
  },
  manages: () => who == 'admin',
);

/// What a group can be for in the tests.
const choices = <WhatsappAudienceKind, List<WhatsappAudienceChoice>>{
  WhatsappAudienceKind.classOf: [(id: 'class-1', name: 'Yoga Flow'), (id: 'class-2', name: 'Pottery')],
  WhatsappAudienceKind.site: [(id: 'site-1', name: 'Harbour')],
};

/// Shows [child], a whole [page] or a part of one, over [groups]; the addresses that were opened outside are added to [opened].
Future<void> pump(WidgetTester tester, Widget child, WhatsappGroupRepository groups, {List<Uri>? opened, Locale locale = const Locale('en'), bool page = false, List<Override> more = const []}) async {
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        invalidationLookupProvider.overrideWithValue(invalidationFor), // what is read again after a change, as in the app
        whatsappGroupRepositoryProvider.overrideWithValue(groups),
        whatsappAudienceChoicesProvider.overrideWith((ref, of) async => choices),
        linkLauncherProvider.overrideWithValue((uri) async {
          opened?.add(uri);
          return true;
        }),
        ...more,
      ],
      child: MaterialApp(
        // a new app for each call: a sheet left open by the last one goes with it
        key: UniqueKey(),
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: page ? child : Scaffold(body: ListView(children: [child])),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
