// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a reader sees of a list while the business changes, while the same
// business is read again, and when a read fails.
import 'dart:async';

import 'package:deskilo/core/state/settled_value.dart';
import 'package:deskilo/core/ui/async_read_body.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The question the list answers: which business is open.
final _open = NotifierProvider<_Open, String>(_Open.new);

class _Open extends Notifier<String> {
  @override
  String build() => 'A';

  void change(String to) => state = to;
}

/// What the server answers next, one completer for each read.
final _answers = <Completer<List<String>>>[];

final _list = FutureProvider<List<String>>((ref) {
  ref.watch(_open);
  final answer = Completer<List<String>>();
  _answers.add(answer);
  return answer.future;
}, retry: (_, _) => null);

void main() {
  late ProviderContainer container;

  AsyncValue<List<String>> read() => container.read(_list);

  /// The next read answers [items], or fails without them.
  Future<void> answer([List<String>? items]) async {
    items == null ? _answers.last.completeError(StateError('offline')) : _answers.last.complete(items);
    await pumpEventQueue();
  }

  setUp(() async {
    _answers.clear();
    container = ProviderContainer.test();
    container.listen(_list, (_, _) {}, onError: (_, _) {});
    expect(read().settled, isNull, reason: 'nothing was read yet');
    await answer(['a']);
    expect(read().settled, ['a']);
  });

  test('null from the change on, until the new business answered', () async {
    container.read(_open.notifier).change('B');
    expect(read().value, ['a'], reason: 'the value kept is the one of the business before');
    expect(read().settled, isNull);
    expect(ReadsAnswer.settled([read()]).waiting, isTrue);
    await answer(['b']);
    expect(read().settled, ['b']);
    expect(ReadsAnswer.settled([read()]).waiting, isFalse);
  });

  test('the list stays while the same business is read again', () async {
    container.invalidate(_list);
    expect(read().isLoading, isTrue);
    expect(read().settled, ['a']);
    expect(ReadsAnswer.settled([read()]).waiting, isFalse);
    await answer(['a', 'a2']);
    expect(read().settled, ['a', 'a2']);
  });

  test('null when the read failed, for the new business and for the same one', () async {
    container.invalidate(_list);
    read();
    await answer();
    expect(read().value, ['a']);
    expect(read().settled, isNull);
    expect(ReadsAnswer.settled([read()]).failure, isA<StateError>());

    container.read(_open.notifier).change('B');
    read();
    await answer();
    expect(read().settled, isNull, reason: 'the kept value may be the one of the business before');

    container.invalidate(_list);
    read();
    await answer(['b']);
    expect(read().settled, ['b']);
  });
}
