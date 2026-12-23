// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A message while the app is being filmed: the page shows no true name, in a list, in the message itself, in a quote and
// in the field it is written in; what is sent and kept as a draft carries the true names.
import 'package:deskilo/core/privacy/recording_privacy.dart';
import 'package:deskilo/features/workspace/domain/member_note_refs.dart';
import 'package:deskilo/features/workspace/presentation/widgets/member_note_body.dart';
import 'package:deskilo/features/workspace/presentation/widgets/member_note_composer.dart';
import 'package:deskilo/features/workspace/providers/recorded_note_words.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart' show memberNamesAsSentProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/recording_switch.dart';

const _reservation = '[res:0b8e3c1a-1111|Ana Lima · Desk 4 · 3 Aug]';
const _invoice = '[ref:invoice:0b8e3c1a-2222|INV-7 · Ana Lima]';
const _mention = '[at:0b8e3c1a-3333|Ana Lima]';

/// A message for each way a person is named in one.
const Map<String, String> _bodies = {
  'a reservation': 'see $_reservation',
  'an invoice': 'see $_invoice',
  'a mention': 'ask $_mention',
  'a mention as plain text': 'ask @Ana Lima, please',
  'a quote inside': 'you wrote [quote:0b8e3c1a-4444|Ana Lima is late] yesterday',
  'a reference cut short': 'see [res:0b8e3c1a-1111|Ana Lima · De',
};

void main() {
  for (final MapEntry(key: what, value: body) in _bodies.entries) {
    testWidgets('$what names nobody while the app is being filmed, and the person otherwise', (tester) async {
      final recorder = recordingSwitch();
      await pumpApp(
        tester,
        Scaffold(
          body: Consumer(
            builder: (_, ref, _) => Column(
              children: [
                // a message cut short exists only in a list
                if (what != 'a reference cut short') MemberNoteBody(body: body),
                Text(notePreview(body, words: ref.watch(noteWordsShownProvider)), key: const ValueKey('row')),
              ],
            ),
          ),
        ),
        overrides: [...standardTestOverrides(), recorder.override],
      );
      await tester.pumpAndSettle();
      final named = find.textContaining('Ana Lima', findRichText: true);
      expect(named, findsWidgets);
      ProviderScope.containerOf(tester.element(find.byKey(const ValueKey('row'))))
          .read(recorder.filming.notifier)
          .turn(on: true);
      await tester.pumpAndSettle();
      expect(named, findsNothing);
      expect(notePlainText(body), contains('Ana Lima'), reason: 'a copy keeps what is stored');
    });
  }

  testWidgets('a draft opens masked, follows the switch, and is sent and kept with the true names', (tester) async {
    final recorder = recordingSwitch(start: true);
    const draft = 'hello $_reservation and $_mention, see $_invoice';
    String? kept, sent;
    await pumpApp(
      tester,
      Scaffold(
        body: MemberNoteComposer(
          autofocus: false,
          referencesAllowed: false,
          seedBody: draft,
          quoted: (id: '0b8e3c1a-5555', preview: 'Ana Lima is late'),
          onCancelQuote: () {},
          onChanged: (text) => kept = text,
          onSend: (body) async {
            sent = body;
            return false;
          },
        ),
      ),
      overrides: [...standardTestOverrides(), recorder.override],
    );
    await tester.pumpAndSettle();
    final field = tester.widget<EditableText>(find.byType(EditableText).first).controller;
    final film = ProviderScope.containerOf(tester.element(find.byType(MemberNoteComposer))).read(recorder.filming.notifier);
    expect(find.textContaining('Ana Lima'), findsNothing);
    expect(field.text, contains('Desk 4'));

    await tester.enterText(find.byType(EditableText).first, '${field.text}!');
    expect(kept, '$draft!');

    film.turn(on: false);
    await tester.pumpAndSettle();
    expect(field.text, '$draft!');
    expect(find.textContaining('Ana Lima'), findsWidgets);

    film.turn(on: true);
    await tester.pumpAndSettle();
    expect(find.textContaining('Ana Lima'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('member-note-send')));
    await tester.pumpAndSettle();
    expect(sent, '${quoteToken('0b8e3c1a-5555', 'Ana Lima is late')}\n$draft!');
  });

  /// The composer of a group that stores a mention as plain text, with [people] as its page names them and [names] as
  /// they are called, null when that cannot be read. Answers what was sent last.
  Future<String? Function()> pumpGroup(
    WidgetTester tester,
    RecordingOverride recorder, {
    required List<({String id, String name})> people,
    required Map<String, String>? names,
    String? draft,
    ValueChanged<String>? onChanged,
  }) async {
    String? sent;
    await pumpApp(
      tester,
      Scaffold(
        body: MemberNoteComposer(
          autofocus: false,
          referencesAllowed: false,
          mentionCandidates: people,
          seedBody: draft,
          onChanged: onChanged,
          onSend: (body) async {
            sent = body;
            return false;
          },
        ),
      ),
      overrides: [
        ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace()),
        recorder.override,
        memberNamesAsSentProvider.overrideWith(
          (ref) async => names ?? (throw StateError('the names cannot be read')),
        ),
      ],
    );
    await tester.pumpAndSettle();
    return () => sent;
  }

  testWidgets('a group without tokens: a draft names nobody while filming and is sent as it was written', (tester) async {
    final recorder = recordingSwitch(start: true);
    const draft = 'ask @Ana Maria, then @Ana or @Ana Maria and @Bea Ruiz\nmail ana@example.test';
    final shown = recordingName('m-2', 'Ana Maria');
    final sent = await pumpGroup(
      tester,
      recorder,
      draft: draft,
      // the page may hold a true name still, or an invented one already
      people: [(id: 'm-1', name: 'Ana'), (id: 'm-2', name: shown)],
      names: {'m-1': 'Ana', 'm-2': 'Ana Maria'},
    );
    final field = tester.widget<EditableText>(find.byType(EditableText).first).controller;
    final film = ProviderScope.containerOf(tester.element(find.byType(MemberNoteComposer))).read(recorder.filming.notifier);

    void namesNobody() {
      expect(field.text, isNot(matches('Ana|Maria|Bea|Ruiz')));
      expect('@$shown'.allMatches(field.text), hasLength(2));
      expect(field.text, endsWith('\nmail ana@example.test'));
    }

    Future<void> sendsTheDraft() async {
      await tester.tap(find.byKey(const ValueKey('member-note-send')));
      await tester.pumpAndSettle();
      expect(sent(), draft);
    }

    namesNobody();
    await sendsTheDraft();

    film.turn(on: false);
    await tester.pumpAndSettle();
    expect(field.text, draft);

    film.turn(on: true);
    await tester.pump(Duration.zero);
    expect(field.text, isNot(contains('Maria')), reason: 'not even before the names are read');
    await tester.pumpAndSettle();
    namesNobody();
    await sendsTheDraft();
  });

  testWidgets('names that cannot be read: nobody is named, and the draft is kept and sent as it was written', (
    tester,
  ) async {
    final recorder = recordingSwitch(start: true);
    const draft = 'ask @ana de lima today\nmail ana@example.test';
    String? kept;
    final sent = await pumpGroup(
      tester,
      recorder,
      draft: draft,
      // the page still holds the true name
      people: [(id: 'm-1', name: 'ana de lima')],
      names: null,
      onChanged: (text) => kept = text,
    );
    final field = tester.widget<EditableText>(find.byType(EditableText).first).controller;
    expect(field.text, isNot(contains('lima')));
    await tester.enterText(find.byType(EditableText).first, '${field.text}!');
    expect(kept, '$draft!');

    await tester.tap(find.byKey(const ValueKey('member-note-mention')));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.alternate_email), findsNWidgets(2), reason: 'the button and the one person');
    expect(find.textContaining('lima'), findsNothing);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('member-note-send')));
    await tester.pumpAndSettle();
    expect(sent(), '$draft!');
  });

  testWidgets('a name in another spelling than the one that is sent is masked as well', (tester) async {
    final recorder = recordingSwitch(start: true);
    const draft = 'ask @Ana Lima today\nor @Ana de Lima';
    String? kept;
    final account = (await FakeWorkspaceRepository.withWorkspace().fetchMembers('ws-1')).first;
    final sent = await pumpGroup(
      tester,
      recorder,
      draft: draft,
      people: [(id: account.userId, name: 'Ana Lima')],
      names: {account.id: 'Ana LIMA'},
      onChanged: (text) => kept = text,
    );
    final spelled = find.textContaining(RegExp('lima', caseSensitive: false), findRichText: true);
    final field = tester.widget<EditableText>(find.byType(EditableText).first).controller;
    expect(field.text, isNot(matches(RegExp('lima', caseSensitive: false))));
    await tester.enterText(find.byType(EditableText).first, '${field.text}!');
    expect(kept, '$draft!');

    await tester.tap(find.byKey(const ValueKey('member-note-mention')));
    await tester.pumpAndSettle();
    expect(find.text(recordingName(account.userId, 'Ana Lima')), findsOneWidget);
    expect(spelled, findsNothing);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('member-note-send')));
    await tester.pumpAndSettle();
    expect(sent(), '$draft!');
  });

  testWidgets('a known name is found only where no longer name can go on', (tester) async {
    final recorder = recordingSwitch(start: true);
    final shown = recordingName('m-1', 'Ana');
    // the sixth has a no-break space
    const longer = ['@Ana-Maria', "@Ana d'Alba", '@Ana d’Alba', '@Ana de Lima', '@Ana de la Vega', '@Ana\xA0Ruiz', '@Ana.Maria'];
    final draft = ['@Ana, please', '@Ana can you come', ...longer, 'thanks'].join('\n');
    final sent = await pumpGroup(
      tester,
      recorder,
      draft: draft,
      people: [(id: 'm-1', name: shown)],
      names: {'m-1': 'Ana'},
    );
    final field = tester.widget<EditableText>(find.byType(EditableText).first).controller;
    final lines = field.text.split('\n');
    expect(lines, hasLength(longer.length + 3));
    expect(lines.take(2), ['@$shown, please', '@$shown can you come']);
    expect(lines.last, 'thanks');
    expect(lines.sublist(2, lines.length - 1), everyElement(matches(r'^@…+$')));
    await tester.tap(find.byKey(const ValueKey('member-note-send')));
    await tester.pumpAndSettle();
    expect(sent(), draft);
  });

  test('a shorter name never stands in for the longer one it begins', () {
    const shownOf = {'ana': 'Zoé', 'ana lima': 'Ugo Petit'};
    const draft = '@ana lima can you ask Bea\n@ana lima, please\n@ana, please';
    final shown = recordedMentionsIn(draft, shownOf);
    expect(shown.text.split('\n'), [matches(r'^@…+$'), '@Ugo Petit, please', '@Zoé, please']);
    expect(shown.stored.values, containsAll(['@ana lima can you ask Bea', '@ana lima', '@ana']));
  });

  testWidgets('two people with one invented name are each mentioned as themselves', (tester) async {
    final recorder = recordingSwitch(start: true);
    final invented = recordingName('m-1', 'Ana Lima');
    // somebody else who is given the same name
    final other = [for (var n = 2; n < 9999; n++) 'm-$n'].firstWhere((id) => recordingName(id, 'Bea Ruiz') == invented);
    final sent = await pumpGroup(
      tester,
      recorder,
      people: [(id: 'm-1', name: invented), (id: other, name: invented)],
      names: {'m-1': 'Ana Lima', other: 'Bea Ruiz'},
    );
    for (final shown in ['$invented (2)', invented]) {
      await tester.tap(find.byKey(const ValueKey('member-note-mention')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('mention-$shown')));
      await tester.pumpAndSettle();
    }
    expect(find.textContaining('$invented (2)'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('member-note-send')));
    await tester.pumpAndSettle();
    expect(sent(), '@Bea Ruiz @Ana Lima');
  });
}
