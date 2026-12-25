// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Draws the plan a template stores, spoken as [label]; null when there is nothing to draw.
typedef StoredPlanPicture = Widget? Function(List<Object?> levels, {required String label});

/// Who draws a stored plan: the floor plan's own painter, given by the app, so that a template shows the plan as every
/// other page does. Without it a card shows its words alone.
final storedPlanPictureProvider = Provider<StoredPlanPicture>(
  (ref) =>
      (levels, {required label}) => null,
);
