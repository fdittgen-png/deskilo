// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the owner has chosen on "What kind of business is it?" and what one yes to it writes. The proposal of the kind
// (business_kind_proposal.dart) is ticked whole: every function that comes on and every one that goes off has a box, and
// the owner unticks what they do not want. A box moves the boxes that hang on it, and says which. Pure Dart.
import 'business_kind.dart';
import 'business_kind_proposal.dart';
import 'business_profile.dart';
import 'feature_operation.dart';
import 'known_business_kind.dart';
import 'workspace.dart';
import 'workspace_feature.dart';

/// What one press on a box did to the other boxes: said to the owner, because it may be out of sight.
class KindBoxEffect {
  const KindBoxEffect({required this.feature, required this.comesOn, required this.ticked, required this.others});

  /// The function whose box was pressed.
  final WorkspaceFeature feature;

  /// Whether it is one of those that come on; else one of those that go off.
  final bool comesOn;

  /// Whether its box is ticked now.
  final bool ticked;

  /// The functions whose boxes moved with it.
  final List<WorkspaceFeature> others;
}

/// What works in a business whose invoices still wait for a national channel, in the order it is named.
const _worksWithoutInvoices = [
  WorkspaceFeature.placeBooking,
  WorkspaceFeature.purchaseOrders,
  WorkspaceFeature.stockManagement,
  WorkspaceFeature.sessions,
  WorkspaceFeature.sessionAppointments,
  WorkspaceFeature.serviceFulfilment,
  WorkspaceFeature.messagesHub,
  WorkspaceFeature.publicListings,
];

/// What the owner has chosen so far, and what it proposes.
class BusinessKindChoice {
  BusinessKindChoice(
    this.kinds,
    this.workspace, {
    required this.kind,
    required List<String> more,
    required this.shopType,
    this.floors = 0,
    this.needsConsent = featureNeedsOptIn,
  }) : more = {...more},
       _storedShopType = shopType,
       raw = resolveEnabledFeatures(workspace.featureFlags),
       // places in use are kept unless the owner unticks them
       kept = {if (floors > 0) WorkspaceFeature.placeBooking};

  final List<BusinessKind> kinds;
  final Workspace workspace;

  /// The stored switches the proposal is read against, and the write is conditioned on.
  final Set<WorkspaceFeature> raw;

  /// Which functions ask a question of their own before they come on.
  final bool Function(WorkspaceFeature feature) needsConsent;

  /// The functions this business works with although a need of theirs is switched off.
  Set<WorkspaceFeature> get _marked => featuresWithoutNeeds(workspace.featureFlags);

  /// The primary kind.
  String kind;

  /// The further kinds.
  final Set<String> more;

  /// The business's floors: places in use, kept by default.
  final int floors;

  /// The functions the owner keeps although the kind would switch them off, asked before the lists.
  final Set<WorkspaceFeature> kept;

  /// The type of shop, asked while the business is a shop.
  String shopType;
  final String _storedShopType;

  /// Come on by the proposal, and unticked by the owner.
  final Set<WorkspaceFeature> _left = {};

  /// Ask a question of their own, and ticked by the owner.
  final Set<WorkspaceFeature> _agreed = {};

  /// Go off by the proposal, and unticked by the owner: they stay on.
  final Set<WorkspaceFeature> _staying = {};

  /// What the last press on a box moved besides that box; null when nothing.
  KindBoxEffect? effect;

  /// Whether the business is a shop (primary or further kind): the type is asked.
  bool get isShop => [kind, ...more].any((code) => KnownBusinessKind.fromCode(code)?.asksShopType ?? false);

  /// The type of shop to store: null when the business is no shop or the type did not move.
  String? get newShopType => isShop && shopType != _storedShopType ? shopType : null;

  /// The kind as the owner saw it: its version and digest are what a save checks the registry against.
  BusinessKind get chosen =>
      kinds.where((k) => k.code == kind).firstOrNull ?? BusinessKind(code: kind, sortOrder: 0);

  /// The codes of the further kinds, in the order of the kinds.
  List<String> get moreKinds => [
    for (final k in kinds)
      if (more.contains(k.code)) k.code,
  ];

  /// Makes [code] the primary kind: its proposal starts ticked whole.
  void choose(String code) {
    kind = code;
    more.remove(code);
    _left.clear();
    _agreed.clear();
    _staying.clear();
    effect = null;
  }

  /// Adds the further kind [code], or takes it away.
  void toggleMore(String code) {
    if (!more.remove(code)) more.add(code);
    effect = null;
  }

  /// Keeps the places in use, or lets them go off with the kind.
  void togglePlaces() {
    if (!kept.remove(WorkspaceFeature.placeBooking)) kept.add(WorkspaceFeature.placeBooking);
    effect = null;
  }

  /// Whether the kind would switch place booking off while the business has floors.
  bool get placesAtStake =>
      floors > 0 &&
      effectiveFeatures(raw, country: workspace.countryCode, withoutNeeds: _marked).contains(WorkspaceFeature.placeBooking) &&
      _profile[WorkspaceFeature.placeBooking.dbKey] == false;

  /// The primary kind's profile and the further kinds' requests to switch on.
  Map<String, bool> get _profile => combinedProfile(chosen.profile, [
    for (final k in kinds)
      if (more.contains(k.code) && k.code != kind) k.profile,
  ]);

  /// What the kinds propose, before any box is unticked.
  BusinessKindProposal get proposal =>
      proposalFor(
        profile: _profile,
        raw: raw,
        country: workspace.countryCode,
        kept: kept,
        withoutNeeds: _marked,
      );

  /// Whether [f] waits for a yes of its own: it, or something it brings on, asks one.
  bool _asks(WorkspaceFeature f, Set<WorkspaceFeature> comingOn) =>
      [f, ...requirementChain(f)].any((g) => comingOn.contains(g) && needsConsent(g));

  /// The functions that come on with the one yes.
  List<WorkspaceFeature> get comesOn {
    final all = proposal.switchesOn;
    final set = all.toSet();
    return [
      for (final f in all)
        if (!_asks(f, set)) f,
    ];
  }

  /// The functions that come on only when the owner says so for each.
  List<WorkspaceFeature> get asksFirst {
    final all = proposal.switchesOn;
    final set = all.toSet();
    return [
      for (final f in all)
        if (_asks(f, set)) f,
    ];
  }

  /// The functions that go off.
  List<WorkspaceFeature> get goesOff => proposal.switchesOff;

  /// The functions that work today, are not part of the kind and stay as they are.
  List<WorkspaceFeature> get staysOn {
    final p = proposal;
    final before = effectiveFeatures(raw, country: workspace.countryCode, withoutNeeds: _marked);
    return [
      for (final f in featureManifest.keys)
        if (before.contains(f) &&
            p.flags[f.dbKey] != true &&
            !p.switchesOff.contains(f))
          f,
    ];
  }

  /// Whether the box of [f], one that comes on, is ticked.
  bool comes(WorkspaceFeature f) => asksFirst.contains(f) ? _agreed.contains(f) : !_left.contains(f);

  /// Whether the box of [f], one that goes off, is ticked.
  bool goes(WorkspaceFeature f) => !_staying.contains(f);

  /// Presses the box of [f] among those that come on: ticked, it brings what it needs; unticked, what needs it falls.
  void toggleComing(WorkspaceFeature f) {
    final all = proposal.switchesOn;
    final set = all.toSet();
    final value = !comes(f);
    final moved = [
      for (final g in all)
        if (g == f || (value ? requirementChain(f).contains(g) : requirementChain(g).contains(f)))
          if (comes(g) != value) g,
    ];
    for (final g in moved) {
      if (_asks(g, set)) {
        value ? _agreed.add(g) : _agreed.remove(g);
      } else {
        value ? _left.remove(g) : _left.add(g);
      }
    }
    _moved(f, moved, comesOn: true, ticked: value);
  }

  /// Presses the box of [f] among those that go off: ticked, what needs it goes with it; unticked, it stays with what
  /// needs it and with what it needs.
  void toggleGoing(WorkspaceFeature f) {
    final value = !goes(f);
    final moved = [
      for (final g in goesOff)
        if (g == f || requirementChain(g).contains(f) || (!value && requirementChain(f).contains(g)))
          if (goes(g) != value) g,
    ];
    for (final g in moved) {
      value ? _staying.remove(g) : _staying.add(g);
    }
    _moved(f, moved, comesOn: false, ticked: value);
  }

  /// Remembers what a press on the box of [f] moved besides it.
  void _moved(WorkspaceFeature f, List<WorkspaceFeature> moved, {required bool comesOn, required bool ticked}) {
    final others = [
      for (final g in moved)
        if (g != f) g,
    ];
    effect = others.isEmpty ? null : KindBoxEffect(feature: f, comesOn: comesOn, ticked: ticked, others: others);
  }

  /// The switches one yes writes: the proposal as the boxes stand. With every box ticked it is the proposal itself.
  Map<String, bool> get flags {
    final p = proposal;
    final coming = {
      for (final f in p.switchesOn)
        if (comes(f)) f,
    };
    final flags = {...p.flags};
    for (final f in p.switchesOn) {
      if (!coming.contains(f)) flags.remove(f.dbKey);
    }
    for (final f in p.switchesOff) {
      if (!goes(f)) flags.remove(f.dbKey);
    }
    final before = effectiveFeatures(raw, country: workspace.countryCode, withoutNeeds: _marked);
    final after = _effectiveWith(flags);
    // A switch kept in the store wakes with what it needs, and one that only fell with another stands again when that one
    // stays: the box says otherwise, so the switch is written.
    for (final f in after) {
      if (p.switchesOff.contains(f) && goes(f)) flags[f.dbKey] = false;
      if (!before.contains(f) && !coming.contains(f)) flags[f.dbKey] = false;
    }
    return flags;
  }

  /// The functions that work once [flags] are written.
  Set<WorkspaceFeature> _effectiveWith(Map<String, bool> flags) {
    final byKey = WorkspaceFeature.values.asNameMap();
    final next = {...raw};
    for (final e in flags.entries) {
      e.value ? next.add(byKey[e.key]!) : next.remove(byKey[e.key]);
    }
    return effectiveFeatures(next, country: workspace.countryCode, withoutNeeds: _marked);
  }

  /// Whether the business will write invoices.
  bool get writesInvoices => _effectiveWith(flags).contains(WorkspaceFeature.invoicing);

  /// Whether the business will give sessions and keep categories: what the kinds of activity ticked beside the kind need.
  /// Asked of what the save leaves on, since the kind of business is saved before the activities.
  bool get givesActivities =>
      _effectiveWith(flags).containsAll(const {WorkspaceFeature.sessions, WorkspaceFeature.serviceCategories});

  /// The functions of the kind that work without an invoice, in the order they are named.
  List<WorkspaceFeature> get worksWithoutInvoices {
    final after = _effectiveWith(flags);
    return [
      for (final f in _worksWithoutInvoices)
        if (_profile[f.dbKey] == true && after.contains(f)) f,
    ];
  }
}

/// The types of shop offered for [current]: the types this app knows, and the stored one when it is none of them.
List<String> shopTypesFor(String current) => shopTypes.contains(current) ? shopTypes : [...shopTypes, current];
