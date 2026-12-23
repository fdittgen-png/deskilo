// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Lists kept beside a refresh that found no connection belong to the account that read them: once another account has
// signed in, a failed read shows nothing of the account before.
import 'dart:async';

import 'package:deskilo/core/data/host_read.dart' show HostQuery;
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/core/session/session_source.dart';
import 'package:deskilo/core/state/keeps_shown_people.dart';
import 'package:deskilo/core/state/settled_value.dart';
import 'package:deskilo/features/sessions/domain/my_sessions.dart' show MySessionsComposition;
import 'package:deskilo/features/sessions/domain/session_resources.dart' show SessionPractitioner;
import 'package:deskilo/features/sessions/providers/my_sessions_providers.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart' show sessionPractitionersProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../../helpers/real_async.dart';

/// Waits until the session names [account] and [read] has ended: with a failure when [failed], else with an answer.
Future<void> _until<T>(
  ProviderContainer container,
  String account,
  AsyncValue<T> Function() read, {
  required bool failed,
}) => untilReal(
  () =>
      container.read(sessionStateProvider).value == account &&
      !read().isLoading &&
      read().hasError == failed &&
      (failed || read().hasValue),
  what: failed ? 'the failed read' : 'the read',
);

void main() {
  test('the bookings of the account before are not shown when the read of the next account fails', () async {
    final accounts = StreamController<String?>();
    addTearDown(accounts.close);
    var offline = false;
    final container = ProviderContainer(
      // a failure is final at once: the test is about what stays after it
      retry: (_, _) => null,
      overrides: [
        sessionStateProvider.overrideWith((ref) => accounts.stream),
        recordingPrivacyProvider.overrideWith((ref) => false),
        mySessionsSourcesProvider.overrideWith(
          (ref) async => offline ? throw http.ClientException('connection closed') : const [],
        ),
      ],
    );
    addTearDown(container.dispose);
    final query = HostQuery(from: DateTime(2026, 12), to: DateTime(2027));
    final shown = container.listen(shownMySessionsProvider(query), (_, _) {});
    AsyncValue<MySessionsComposition> composed() => container.read(mySessionsComposerProvider(query));
    accounts.add('first');
    await untilReal(() => shown.read()?.principal == 'first', what: 'the bookings of the first account');
    expect(shown.read()?.principal, 'first');

    offline = true;
    container.invalidate(mySessionsSourcesProvider);
    await _until(container, 'first', composed, failed: true);
    expect(shown.read()?.principal, 'first', reason: 'the same account goes on with what it read');

    accounts.add('second');
    await _until(container, 'second', composed, failed: true);
    expect(composed().value?.principal, 'first', reason: 'the failed read still carries them');
    expect(shown.read(), isNull);
  });

  test('a list by business is not kept once another account has signed in while the page is open', () async {
    final accounts = StreamController<String?>();
    addTearDown(accounts.close);
    var offline = false;
    final list = FutureProvider.autoDispose<List<String>>(
      (ref) async => offline ? throw http.ClientException('connection closed') : const ['Jade'],
      retry: (_, _) => null,
    );
    final page = Provider.autoDispose(
      (ref) => ref.watch(list).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value,
    );
    final container = ProviderContainer(
      overrides: [
        sessionStateProvider.overrideWith((ref) => accounts.stream),
        recordingPrivacyProvider.overrideWith((ref) => false),
      ],
    );
    addTearDown(container.dispose);
    final shown = container.listen(page, (_, _) {});
    accounts.add('first');
    await _until(container, 'first', () => container.read(list), failed: false);
    offline = true;
    container.invalidate(list);
    await _until(container, 'first', () => container.read(list), failed: true);
    expect(shown.read(), ['Jade']);

    accounts.add('second');
    await _until(container, 'second', () => container.read(list), failed: true);
    expect(shown.read(), isNull);
  });

  test('the practitioners read for one account are gone with the page, not kept for the next account', () async {
    var offline = false;
    final practitioners = sessionPractitionersProvider('ws');
    final container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        practitioners.overrideWith(
          (ref) async => offline ? throw http.ClientException('connection closed') : const <SessionPractitioner>[],
        ),
      ],
    );
    addTearDown(container.dispose);
    final page = container.listen(practitioners, (_, _) {});
    await container.read(practitioners.future);
    page.close();
    await container.pump();

    offline = true;
    final again = container.listen(practitioners, (_, _) {});
    await untilReal(() => again.read().hasError, what: 'the failed read');
    expect(again.read().hasValue, isFalse);
  });
}
