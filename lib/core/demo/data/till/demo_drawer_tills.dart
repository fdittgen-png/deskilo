// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4367, #4631, #4668 -- the Demo business's tills: each read with its open session, a till saved (its name, its
// selling place, its drawer settings, checked before anything is written) as the server saves it.
import '../../../codes/dk_code.dart';
import 'demo_drawer_rules.dart';
import 'demo_drawer_setup.dart';
import 'demo_drawer_store.dart';
import 'demo_till_domain.dart';

class DemoDrawerTills {
  DemoDrawerTills(this._t, this._s);

  final DemoDrawerSetup _t;
  final DemoDrawerStore _s;

  DrawerTill _view(DrawerTill t) {
    final s = _s.openOn(t.id);
    return DrawerTill(
      id: t.id,
      name: t.name,
      active: t.active,
      siteId: t.siteId,
      sellingPlaceId: t.sellingPlaceId,
      session: s == null
          ? null
          : DrawerSession(
              id: s.id,
              tillId: s.tillId,
              floatMinor: s.floatMinor,
              openedByMemberId: s.openedBy,
            ),
      denominations: t.denominations,
      receiptOffer: t.receiptOffer,
      drawerTransport: t.drawerTransport,
    );
  }

  Future<List<DrawerTill>> tills(String workspaceId) async => [
    for (final t in _s.tills) _view(t),
  ];

  Future<TillSellingPlaces> sellingPlaces(String workspaceId) async =>
      _t.places();

  Future<DrawerTill> saveTill(
    String workspaceId, {
    required String requestId,
    required DrawerTillEdit till,
  }) async {
    if (_s.answered[requestId] != null) return _s.replayed(requestId);
    final DrawerTillEdit(:tillId, :siteId, :active, :sellingPlaceId) = till;
    final clean = till.name.trim();
    if (clean.isEmpty || clean.length > kTillNameMaxLength) {
      throw demoDrawerRefused(
        DkCode.dkl12,
        'a till has a name',
        reason: 'name',
      );
    }
    final taken = _s.tills.any(
      (t) => t.id != tillId && t.name.toLowerCase() == clean.toLowerCase(),
    );
    if (taken) {
      throw demoDrawerRefused(
        DkCode.dkl12,
        'a till of this business already has this name',
        reason: 'name_taken',
      );
    }
    // a place the till already has is saved as it was read; a new one is a place a till may be given
    final kept = _s.tills.any(
      (t) => t.id == tillId && t.sellingPlaceId == sellingPlaceId,
    );
    if (sellingPlaceId != null &&
        !kept &&
        !_t.places().places.any((p) => p.id == sellingPlaceId)) {
      throw demoDrawerRefused(
        DkCode.dkl12,
        'not a place this business can sell from',
        reason: 'selling_place_unknown',
      );
    }
    // #4631 (1098) -- the drawer settings are checked before anything is written, and saved with the till
    final picked = demoDrawerDenominations(
      _t.currency,
      till.settings.denominations,
    );
    if (tillId == null) {
      final made = demoDrawerSettled(
        DrawerTill(
          id: _s.id('till'),
          name: clean,
          active: active,
          siteId: siteId,
          sellingPlaceId: sellingPlaceId,
        ),
        till.settings,
        picked,
      );
      _s.tills.add(made);
      return _s.answered[requestId] = made;
    }
    final at = _s.tillAt(tillId);
    if (at < 0) {
      throw demoDrawerRefused(
        DkCode.dkl12,
        'not a till of this business',
        reason: 'till_unknown',
      );
    }
    if (!active && _s.openOn(tillId) != null) {
      throw demoDrawerRefused(
        DkCode.dkl12,
        'a till with an open session is closed first',
        reason: 'already_open',
      );
    }
    final was = _s.tills[at];
    final saved = demoDrawerSettled(
      DrawerTill(
        id: tillId,
        name: clean,
        active: active,
        siteId: siteId,
        denominations: was.denominations,
        receiptOffer: was.receiptOffer,
        drawerTransport: was.drawerTransport,
        sellingPlaceId: sellingPlaceId,
      ),
      till.settings,
      picked,
    );
    _s.tills[at] = saved;
    return _s.answered[requestId] = saved;
  }
}
