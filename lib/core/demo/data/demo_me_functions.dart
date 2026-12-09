// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4758 -- what the Demo person's Me space shows, kept in memory as my_me_functions_v1 keeps it: the Demo person hides
// the calendar's export and subscription, to show where a function comes back (Me › Preferences).
import '../../../features/me/domain/me_functions.dart';
import '../demo_fixture.dart';

class DemoMeFunctions implements MeFunctionsRepository {
  DemoMeFunctions._();

  /// The one choice of [fixture]'s person: every read and write of the Demo sees the same.
  factory DemoMeFunctions.of(DemoFixture fixture) =>
      _byFixture[fixture] ??= DemoMeFunctions._();

  static final _byFixture = Expando<DemoMeFunctions>();

  final Set<MeFunction> _hidden = {MeFunction.calendarFeed};

  @override
  Future<Set<MeFunction>> hidden() async => {..._hidden};

  @override
  Future<Set<MeFunction>> set(
    MeFunction function, {
    required bool shown,
  }) async {
    shown ? _hidden.remove(function) : _hidden.add(function);
    return {..._hidden};
  }
}
