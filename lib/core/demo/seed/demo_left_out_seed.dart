// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Rows that do not simply arrive in the Demo: what the library's configuration finds already here, and what a
// deployment leaves behind. Stated as the server lists them.
import '../data/deployment_repository.dart';
import '../data/workspace_repository.dart';
import '../demo_names.dart';

/// Gives the first configuration of the library a service this business has already, a pass that was changed here and a
/// part the business set itself; and gives a deployment a price whose room is not on the other side.
void seedDemoLeftOut(FakeWorkspaceRepository workspaces, FakeDeploymentRepository deployments) {
  deployments.left = {
    'price_rules': [
      {'op': 'add', 'key': DemoNames.of(DemoName.boardroom), 'reason': 'unlinked', 'fields': const ['place']},
    ],
  };
  final template = workspaces.templates.firstOrNull;
  if (template == null) return;
  workspaces.seedRowsThatStay(template.id, [
    {'entity': 'services', 'key': DemoNames.of(DemoName.trialClass), 'reason': 'clash', 'attention': true},
    {
      'entity': 'passes',
      'key': DemoNames.of(DemoName.tenClassCard),
      'reason': 'changed_here',
      'fields': const ['price_minor'],
      'attention': true,
    },
    const {'entity': 'business_kinds', 'key': '', 'reason': 'kept_here', 'attention': true},
  ]);
}
