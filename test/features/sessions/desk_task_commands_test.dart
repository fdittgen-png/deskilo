// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The desk's tasks sent with recovery: a lost answer keeps the request id so the resend is answered once; an answer
// or a refusal ends the intent, so the same content sent later is a new one.
import 'package:deskilo/features/sessions/application/desk_task_commands.dart';
import 'package:deskilo/features/sessions/domain/session_desk_tasks.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/in_memory_desk_tasks.dart';

/// Stands for a connection dropped after the server may have acted.
class _Lost implements Exception {}

/// Stands for the server's refusal.
class _Refused implements Exception {}

const _giveBack = (
  task: DeskTask.giveBack,
  memberId: 'm-clara',
  choice: 'u-13',
  reason: 'The teacher was ill',
  from: null,
  to: null,
);

void main() {
  var n = 0;
  DeskTaskCommands commandsOver(InMemoryDeskTasks port) =>
      DeskTaskCommands(port, newId: () => 'r-${++n}', isLost: (e) => e is _Lost);

  setUp(() => n = 0);

  test('a lost answer keeps the request id: the resend is the same intent', () async {
    final port = InMemoryDeskTasks(refuse: _Lost());
    final commands = commandsOver(port);
    expect(await commands.send('ws-1', _giveBack), isA<_Lost>());
    port.refuse = null;
    expect(await commands.send('ws-1', _giveBack), isNull);
    expect(port.sent.single.requestId, 'r-1');
  });

  test('an answer ends the intent: the same content sent again later is a new give-back', () async {
    final port = InMemoryDeskTasks();
    final commands = commandsOver(port);
    await commands.send('ws-1', _giveBack);
    await commands.send('ws-1', _giveBack);
    expect(port.sent.map((s) => s.requestId), ['r-1', 'r-2']);
  });

  test('a refusal ends the intent and is answered for the form to word', () async {
    final port = InMemoryDeskTasks(refuse: _Refused());
    final commands = commandsOver(port);
    expect(await commands.send('ws-1', _giveBack), isA<_Refused>());
    port.refuse = null;
    await commands.send('ws-1', _giveBack);
    expect(port.sent.single.requestId, 'r-2');
  });

  test('another reason is another intent', () async {
    final port = InMemoryDeskTasks(refuse: _Lost());
    final commands = commandsOver(port);
    await commands.send('ws-1', _giveBack);
    port.refuse = null;
    await commands.send('ws-1', (
      task: DeskTask.giveBack,
      memberId: 'm-clara',
      choice: 'u-13',
      reason: 'Moved by the studio',
      from: null,
      to: null,
    ));
    expect(port.sent.single.requestId, 'r-2');
  });
}
