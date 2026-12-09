// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the routing's pure rules: who administers a space, and the till drawer's settings as the business has them
// (#4367), with the strict ones a business without settings yet is held to.
import '../../settings/settings.dart' show SettingsSet;
import 'demo_routing_features.dart';

/// Whether [me] is an active administrator or owner of the space.
bool demoAdministers(Member? me) =>
    me != null &&
    me.status == MemberStatus.active &&
    (me.isAdmin || me.isOwner);

/// #4367 — the drawer's settings while the business's are still unknown: a blind count, no paid-out allowance.
const demoUnsetDrawerSettings = DrawerSettings(
  blindCount: true,
  byDenomination: false,
  paidOutLimitMinor: 0,
);

/// #4367 — the drawer's settings as the business has them.
DrawerSettings demoDrawerSettingsOf(SettingsSet settings) => DrawerSettings(
  blindCount: settings.read<bool>('counter.blind_count'),
  byDenomination: settings.read<bool>('counter.count_by_denomination'),
  paidOutLimitMinor: settings.read<int>('counter.paid_out_limit_minor'),
);
