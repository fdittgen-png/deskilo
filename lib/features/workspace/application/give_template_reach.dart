// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../domain/template_inspection.dart';
import '../domain/template_repository.dart';
import '../domain/workspace_template.dart';
import '../providers/workspace_providers.dart';

part 'give_template_reach.g.dart';

/// How far a visibility reaches: private < shared < public.
int _reachOf(TemplateVisibility v) => switch (v) {
  TemplateVisibility.private => 0,
  TemplateVisibility.shared => 1,
  TemplateVisibility.public => 2,
  _ => 3,
};

/// The one of [a] and [b] that fewer people read.
TemplateVisibility narrowerReach(TemplateVisibility a, TemplateVisibility b) => _reachOf(a) <= _reachOf(b) ? a : b;

/// Says who may read a saved configuration: the menu of the library and the sheet that shares one both go through here.
class GiveTemplateReach {
  const GiveTemplateReach(this._templates);
  final TemplateRepository _templates;

  /// Gives [template] the reach [to]; false where [confirm] declined. Reaching more people is confirmed first, against
  /// what the server says the configuration carries now; reaching fewer is not. Throws whatever the repository throws.
  Future<bool> give(
    WorkspaceTemplate template,
    TemplateVisibility to, {
    required Future<bool> Function(TemplateInspection inspection) confirm,
  }) async {
    if (_reachOf(to) > _reachOf(template.visibility) &&
        !await confirm(await _templates.inspectWorkspaceTemplate(template.id))) {
      return false;
    }
    await _templates.setWorkspaceTemplateVisibility(template.id, to);
    return true;
  }
}

/// The write of who may read a configuration.
@riverpod
GiveTemplateReach giveTemplateReach(Ref ref) => GiveTemplateReach(ref.watch(workspaceRepositoryProvider));
