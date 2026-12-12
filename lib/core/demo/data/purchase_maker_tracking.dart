// SPDX-License-Identifier: AGPL-3.0-or-later

/// Track both maker and submitter across Demo persona changes.
mixin DemoPurchaseMakerTracking {
  String Function() get actor;
  /// Demo commands recheck access independently of the displayed action.
  bool Function(String workspaceId)? mayDecide;

  void requireDemoDecisionAccess(String workspaceId) {
    if (mayDecide?.call(workspaceId) == false) {
      throw StateError('purchase decision is not available');
    }
  }

  final Map<String, String> billMaker = {};
  final Map<String, String> billSubmitter = {};

  /// #4857 -- the member whose purchases alone the viewer reads (the server's policy), or null when they read all.
  String? Function()? ownOnlyFor;

  bool isDemoMaker(String id) =>
      billMaker[id] == actor() || billSubmitter[id] == actor();

  /// #4968 -- the Demo's `purchase.single_approval_below_units`: below it, the maker may also release its own held bill.
  int singleApprovalBelowUnits = 0;
}
