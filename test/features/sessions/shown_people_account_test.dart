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
import 'package:deskilo/features/sessions/providers/my_sessions_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

/// Lets the streams and reads answer, the tries a read of the bookings makes again (200 and 400 ms) included.
Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 750));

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
    accounts.add('first');
    await _settle();
    expect(shown.read()?.principal, 'first');

    offline = true;
    container.invalidate(mySessionsSourcesProvider);
    await _settle();
    expect(shown.read()?.principal, 'first', reason: 'the same account goes on with what it read');

    accounts.add('second');
    await _settle();
    final read = container.read(mySessionsComposerProvider(query));
    expect(read.value?.principal, 'first', reason: 'the failed read still carries them');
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
    await _settle();
    offline = true;
    container.invalidate(list);
    await _settle();
    expect(shown.read(), ['Jade']);

    accounts.add('second');
    await _settle();
    expect(shown.read(), isNull);
  });
}
