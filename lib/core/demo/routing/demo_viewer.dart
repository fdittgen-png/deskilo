// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who looks at the Demo now. "View as" ends one container and opens the next over the same session, and what a visitor
// made outlives both: a rule those records ask of the person or of the settings goes through the viewer of the container
// that is open, never through a ref of the one that is gone.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRegime, vatRegimeFromWire;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../settings/settings.dart' show SettingsSet;
import 'demo_routing_features.dart';

/// One viewer per container. It watches nothing, so it lives exactly as long as its container does.
final _viewer = Provider<DemoViewer>(DemoViewer._);

/// The person and the settings one container of the Demo looks through, read anew at each question. Once its container
/// is gone it knows nobody and no settings: work still under way then goes on under the defaults instead of failing.
class DemoViewer {
  DemoViewer._(this._ref);

  /// The viewer of the container [ref] belongs to.
  factory DemoViewer.of(Ref ref) => ref.read(_viewer);

  final Ref _ref;

  /// What the person looking may do in the open business.
  Set<WorkspacePermission> get permissions => _ref.mounted ? _ref.read(myPermissionsProvider) : const {};

  /// Whether members' time on projects is on in the open business.
  bool get timeIsOn =>
      _ref.mounted &&
      _ref
          .read(enabledFeaturesSyncProvider)
          .containsAll({WorkspaceFeature.standaloneInvoicing, WorkspaceFeature.projectTime});

  /// Whether the open business books places.
  bool get booksPlaces =>
      _ref.mounted && _ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.placeBooking);

  /// Whether the open business says what its items are made of.
  bool get namesComponents =>
      _ref.mounted && _ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.stockRecipes);

  /// Whether the open business has special offers on.
  bool get usesPromotions =>
      _ref.mounted && _ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.promotions);

  /// Whether the open business charges VAT.
  bool get chargesVat =>
      _ref.mounted &&
      vatRegimeFromWire(_ref.read(currentWorkspaceProvider).value?.vatRegime ?? '') == VatRegime.vatRegistered;

  /// Whether they may read what the business earns.
  bool get seesFinances => permissions.contains(WorkspacePermission.viewFinances);

  /// Whether they may set up an item: its price or its stock.
  bool get setsUpItems =>
      permissions.any(const {WorkspacePermission.manageServices, WorkspacePermission.manageStock}.contains);

  /// Whether they may record their own time on projects.
  bool get recordsTime => permissions.contains(WorkspacePermission.recordProjectTime);

  /// Whether they may invoice, and so look after the projects.
  bool get invoices => permissions.contains(WorkspacePermission.issueInvoices);

  /// Whether the open business uses its customers' own codes, which takes the stock too.
  bool get usesCustomerCodes => _ref.mounted && _ref.read(customerItemCodesOnProvider);

  /// Whether they may read the business's customers.
  bool get readsCustomers => permissions.any(const {
    WorkspacePermission.viewFinances,
    WorkspacePermission.issueInvoices,
    WorkspacePermission.manageBillingCustomers,
  }.contains);

  /// Whether they look after everybody's bookings.
  bool get managesBookings => permissions.contains(WorkspacePermission.manageReservations);

  /// Whether they may book a place for themselves.
  bool get makesBookings => permissions.contains(WorkspacePermission.makeReservations);

  /// Whether they see and change what the business buys, and what it may cost.
  bool get managesPurchases => permissions.contains(WorkspacePermission.managePurchases);

  /// Whether they may enter the opening stock: they keep the stock and may approve an adjustment, as the server asks.
  bool get mayOpenStock =>
      permissions.containsAll({WorkspacePermission.manageStock, WorkspacePermission.approveStockAdjustments});

  /// The person looking, as a member of the open business; null while they are not known.
  String? get memberId => _ref.mounted ? _ref.read(myMemberProvider).value?.id : null;

  /// The settings of the open business; null while they are not known.
  SettingsSet? get settings => _ref.mounted ? _ref.read(currentSettingsProvider).value : null;
}
