// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a page may still show of a read after the server refused it: nothing of the earlier answer, whatever fails after
// the refusal, until the server answers again. Every other failure leaves the earlier answer in place.
import 'dart:async';

import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/state/kept_unless_refused.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const _denied = PostgrestException(message: 'permission denied', code: PgCode.insufficientPrivilege);

/// A read whose outcome the test decides, seen as a page sees it: every state of it goes through [keptUnlessRefused].
class _Page<T> {
  _Page(T first) : _outcome = (() => first) {
    addTearDown(_container.dispose);
    _container.listen(_provider, (_, now) => shown = keptUnlessRefused(now), fireImmediately: true);
  }

  T Function() _outcome;
  final _container = ProviderContainer(retry: (_, _) => null);
  late final _provider = FutureProvider<T>((_) => _outcome());

  /// What the page may show now.
  late AsyncValue<T> shown;

  /// The read is asked again and answers [value].
  Future<void> answers(T value) => _again(() => value);

  /// The read is asked again and fails with [error].
  Future<void> fails(Object error) => _again(() => Error.throwWithStackTrace(error, StackTrace.current));

  Future<void> _again(T Function() outcome) async {
    _outcome = outcome;
    _container.invalidate(_provider);
    await _container.pump();
  }
}

void main() {
  test('a refused answer stays away through whatever fails after it, until the server answers again', () async {
    final page = _Page(['Yoga']);
    expect(page.shown.value, ['Yoga']);
    await page.fails(_denied);
    expect(page.shown.hasValue, isFalse);
    expect(page.shown.error, _denied);
    await page.fails(TimeoutException('no answer'));
    expect(page.shown.hasValue, isFalse, reason: 'the refusal stands: a missing answer does not give the access back');
    expect(page.shown.error, isA<TimeoutException>());
    await page.answers(['Pilates']);
    expect(page.shown.value, ['Pilates']);
  });

  test('the same answer given again is shown again, and stays through a failure that is no refusal', () async {
    const classes = ['Yoga'];
    final page = _Page(classes);
    await page.fails(_denied);
    await page.answers(classes);
    expect(page.shown.value, classes);
    await page.fails(TimeoutException('no answer'));
    expect(page.shown.value, classes);
  });

  test('a failure that is no refusal leaves the earlier answer in place', () async {
    final page = _Page(['Yoga']);
    await page.fails(TimeoutException('no answer'));
    expect(page.shown.value, ['Yoga']);
    await page.fails(StateError('a fault'));
    expect(page.shown.value, ['Yoga']);
  });

  test('a number is hidden while the refusal stands', () async {
    final page = _Page(7);
    await page.fails(_denied);
    expect(page.shown.hasValue, isFalse);
  });
}
