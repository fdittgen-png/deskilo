// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Rows that do not simply arrive in the Demo: what the library's configuration finds already here, and what a
// deployment leaves behind.
import '../../../features/workspace/domain/configuration_refusal.dart';
import '../../../features/workspace/domain/template_preview.dart';
import '../data/deployment_repository.dart';
import '../data/workspace_repository.dart';
import '../demo_names.dart';

/// Gives the first configuration of the library a pass this business has already, one that was changed here and one part
/// the business set itself; and gives a deployment a price whose room is not on the other side.
void seedDemoLeftOut(FakeWorkspaceRepository workspaces, FakeDeploymentRepository deployments) {
  deployments.left = {
    'price_rules': [
      ConfigurationRefusal(
          entity: 'price_rules',
          code: ConfigurationRefusalCode.unlinked,
          name: DemoNames.of(DemoName.boardroom),
          field: 'place'),
    ],
  };
  final template = workspaces.templates.firstOrNull;
  if (template == null) return;
  workspaces.templatePreviews[template.id] = TemplatePreview(
    compatibility: TemplateCompatibility.supported,
    groups: [
      TemplateGroupPreview(
        group: TemplateGroup.space,
        wire: TemplateGroup.space.wire,
        state: TemplateGroupState.isNew,
        itemCount: template.counts.seats + template.counts.desks + template.counts.levels,
      ),
      TemplateGroupPreview(
        group: TemplateGroup.pricingCredits,
        wire: TemplateGroup.pricingCredits.wire,
        state: TemplateGroupState.change,
        itemCount: 1,
        notes: [
          (
            entity: 'services',
            name: DemoNames.of(DemoName.trialClass),
            reason: TemplateRowReason.clash,
            fields: const [],
          ),
          (
            entity: 'passes',
            name: DemoNames.of(DemoName.tenClassCard),
            reason: TemplateRowReason.changedHere,
            fields: const ['price_minor'],
          ),
          (entity: 'business_kinds', name: '', reason: TemplateRowReason.keptHere, fields: const []),
        ],
      ),
    ],
  );
}
