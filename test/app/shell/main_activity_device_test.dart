// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4620 -- the main activity a device puts first: it wins over the business's choice, a value no activity carries is
// no choice, an unreadable store keeps the business's order, and "as the business set it" removes the choice.
import 'package:deskilo/app/shell/main_activities.dart';
import 'package:deskilo/app/shell/main_activity_device.dart';
import 'package:deskilo/app/shell/main_activity_lead.dart';
import 'package:deskilo/core/demo/data/device_prefs.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Unreadable implements MainActivityFirstStore {
  @override
  Future<String?> read() => Future.error(StateError('no storage'));

  @override
  Future<void> write(String? activity) async {}
}

Future<ProviderContainer> _with(MainActivityFirstStore store) async {
  final c = ProviderContainer(
    overrides: [mainActivityFirstStoreProvider.overrideWithValue(store)],
  );
  addTearDown(c.dispose);
  await c.read(deviceFirstActivityProvider.future);
  return c;
}

const _business = MainActivityLead(
  staff: MainActivity.calendar,
  member: MainActivity.reserve,
);

void main() {
  test(
    'the device\'s choice wins over the business\'s, for every role',
    () async {
      final c = await _with(
        InMemoryMainActivityFirstStore()..activity = 'till',
      );
      expect(
        c.read(mainActivityLeadProvider),
        const MainActivityLead(
          staff: MainActivity.till,
          member: MainActivity.till,
        ),
      );
    },
  );

  test('without a choice, or with a value no activity carries, the business decides', () async {
    for (final stored in [null, 'bogus']) {
      final c = await _with(
        InMemoryMainActivityFirstStore()..activity = stored,
      );
      expect(c.read(mainActivityLeadProvider), _business, reason: '$stored');
    }
  });

  test('an unreadable store keeps the business\'s order', () async {
    final c = await _with(_Unreadable());
    expect(c.read(deviceFirstActivityProvider).value, isNull);
    expect(c.read(mainActivityLeadProvider), _business);
  });

  test(
    'a choice is kept on the device, and "as the business set it" removes it',
    () async {
      final store = InMemoryMainActivityFirstStore();
      final c = await _with(store);
      await c
          .read(deviceFirstActivityProvider.notifier)
          .set(MainActivity.classes);
      expect(store.activity, 'classes');
      expect(c.read(mainActivityLeadProvider).member, MainActivity.classes);
      await c.read(deviceFirstActivityProvider.notifier).set(null);
      expect(store.activity, isNull);
      expect(c.read(mainActivityLeadProvider), _business);
    },
  );
}
