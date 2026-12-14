// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3550 — the Demo's kinds of business: the rows 0703 seeds (and 0834's
// freelancer), with the profiles 0709 and 0834 give them. The kind is kept in the Demo's settings, as the
// server keeps it in the registry.
import '../../../features/workspace/domain/business_kind.dart';
import '../../../features/workspace/domain/business_profile.dart';
import '../../../features/workspace/domain/known_business_kind.dart';
import '../../settings/settings.dart';

/// The profile of a kind without places (#3863: the Demo practice is
/// seeded with it).
const demoNoPlacesProfile = {
  'placeBooking': false,
  'moneyTab': true,
  'services': true,
  'invoicing': true,
  'onlinePayments': true,
  'messagesHub': true,
  'publicListings': true,
};

/// #4365 — the shop's profile: the stock, the catalogue and the purchases, no places, no provider, no public page.
const demoShopProfile = {
  'placeBooking': false,
  'moneyTab': true,
  'services': true,
  'invoicing': true,
  'purchases': true,
  'purchaseOrders': true,
  'stockManagement': true,
  'stockReceiving': true,
  'stockTakeOut': true,
  'stockLots': true,
  'stockReorder': true,
  'stockItemGroups': true,
  'stockScanning': true,
  // #4954 -- the shop sells at its till: the receipts and the till sessions, over the standalone invoicing they need
  'standaloneInvoicing': true,
  'counterReceipts': true,
  'counterTillSessions': true,
};

/// #3641 — the profile of a studio, a practice and a salon, as 1065 and 1073 give it on the server: no places, the
/// sessions given of their services and the passes that pay for them. The Demo studio is configured through it.
const demoSessionKindProfile = {...demoNoPlacesProfile, 'sessions': true, 'sessionPasses': true};

/// #4168 — the freelancer's profile: the money side of a one-person service
/// business, no places, no provider, no messages, no public page.
const demoFreelancerProfile = {
  'placeBooking': false,
  'moneyTab': true,
  'services': true,
  'invoicing': true,
  'billingCustomers': true,
  'customerQuotes': true,
  'standaloneInvoicing': true,
  'serviceFulfilment': true,
  'purchases': true,
};

/// The Demo's kinds, as [DemoBusinessKindRepository.kinds] answers them.
const demoBusinessKinds = [
  // #4619 switching back to coworking restores the places
  BusinessKind(code: 'coworking', sortOrder: 10, profile: {'placeBooking': true}),
  BusinessKind(code: 'studio', sortOrder: 20, profile: demoSessionKindProfile),
  BusinessKind(code: 'practice', sortOrder: 30, profile: demoSessionKindProfile),
  BusinessKind(code: 'salon', sortOrder: 40, profile: demoSessionKindProfile),
  BusinessKind(code: 'freelancer', sortOrder: 45, profile: demoFreelancerProfile),
  BusinessKind(code: 'shop', sortOrder: 47, profile: demoShopProfile),
  BusinessKind(code: 'service', sortOrder: 50, profile: demoNoPlacesProfile),
];

/// The profile the Demo's kind [kind] proposes: a Demo business set up as that kind is made with it (#3641).
Map<String, bool> demoKindProfile(KnownBusinessKind kind) =>
    demoBusinessKinds.firstWhere((k) => k.code == kind.code).profile;

class DemoBusinessKindRepository implements BusinessKindRepository {
  const DemoBusinessKindRepository(this._settings);

  final SettingsStore _settings;

  @override
  Future<List<BusinessKind>> kinds() async => demoBusinessKinds;

  @override
  Future<void> setKind(
    String workspaceId, {
    required String kind,
    required List<String> moreKinds,
  }) async {
    await _settings.setValue(
      workspaceId: workspaceId,
      key: businessKindKey,
      value: kind,
    );
    await _settings.setValue(
      workspaceId: workspaceId,
      key: businessMoreKindsKey,
      value: [
        for (final k in moreKinds)
          if (k != kind) k,
      ].join(','),
    );
  }

  @override
  Future<BusinessKindApplied> applyKind(
    String workspaceId, {
    required String requestId,
    required ReviewedKind reviewed,
    required Map<String, bool> flags,
    required Map<String, bool> expected,
  }) => throw const BusinessKindApplyUnsupported();
}
