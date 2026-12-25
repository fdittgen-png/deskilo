// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The picture of a template's plan, composed here where the plan and the templates are both visible.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../features/plan/domain/stored_plan.dart';
import '../features/plan/presentation/widgets/setup_plan_thumbnail.dart';
import '../features/workspace/providers/stored_plan_picture.dart';

/// Gives the template cards the painter of the floor plan.
final Override storedPlanPictureFromApp = storedPlanPictureProvider.overrideWithValue(_draw);

/// The level of [levels] with the most seats as a small picture, null when no level can be drawn.
Widget? _draw(List<Object?> levels, {required String label}) {
  final plan = storedFloorPlan(levels);
  return plan == null ? null : SetupPlanThumbnail(plan: plan, levelName: label, label: label);
}
