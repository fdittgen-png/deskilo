// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../domain/workspace_template.dart';
import '../../providers/stored_plan_picture.dart';
import '../template_words.dart';

/// The drawn plan of [template], its spoken label naming the plan and what it holds; null when it has none to draw.
Widget? templatePlanPicture(BuildContext context, WidgetRef ref, WorkspaceTemplate template) {
  final l10n = context.l10n;
  final picture = ref.watch(storedPlanPictureProvider)(
    template.floorPlan,
    label: l10n.templatePlanPictureLabel(templateName(l10n, template), templateCounts(l10n, template)),
  );
  return picture == null ? null : Align(child: picture);
}
