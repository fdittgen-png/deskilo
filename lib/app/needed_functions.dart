// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which function of the business a button of another feature needs, for the seam in core/navigation/needed_function.dart.
// Wired in by feature_sheets_wiring.dart.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;

import '../core/navigation/needed_function.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/presentation/widgets/feature_needed_here.dart';
import '../features/workspace/providers/feature_off_now.dart';

/// The needed functions as switches of the business.
class SwitchedFunctions implements NeededFunctions {
  const SwitchedFunctions();

  /// The switch of [function].
  static WorkspaceFeature featureOf(NeededFunction function) => switch (function) {
    NeededFunction.customerInvoices => WorkspaceFeature.standaloneInvoicing,
    NeededFunction.expenses => WorkspaceFeature.supplyExpenses,
    NeededFunction.placeBooking => WorkspaceFeature.placeBooking,
  };

  @override
  Widget around(NeededFunction function, {required NeededFunctionButton button, required CrossAxisAlignment align}) =>
      FeatureNeededHere(feature: featureOf(function), button: button, align: align);

  @override
  Future<bool> isOffNow(WidgetRef ref, NeededFunction function) => featureIsOffNow(ref, featureOf(function));
}
