// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo/features/workspace/domain/deployment.dart';

/// #988 — the deployment engine in memory: the server's registry, a
/// preview the test seeds, and a journal that records what was asked.
class FakeDeploymentRepository implements DeploymentRepository {
  FakeDeploymentRepository({
    List<DeployableEntity>? registry,
    String Function()? actor,
    DateTime Function()? clock,
  })  : registry = registry ?? defaultRegistry,
        actor = actor ?? (() => 'Flo'),
        clock = clock ?? (() => DateTime.utc(2026, 9, 7, 10));

  /// Who a deployment is stamped with, and when (#2327: the demo's own
  /// cast and clock).
  final String Function() actor;
  final DateTime Function() clock;

  /// Refuses while deployments are off in the business that is written, [toWorkspaceId]; the Demo wires it, a test that
  /// wires none has them on.
  void Function(String toWorkspaceId)? requireDeployments;

  static const defaultRegistry = [
    DeployableEntity(key: 'identity', kind: 'configuration'),
    DeployableEntity(key: 'vat', kind: 'master_data'),
    DeployableEntity(key: 'tariffs', kind: 'master_data', requires: ['vat']),
    DeployableEntity(key: 'services', kind: 'master_data', requires: ['vat']),
    DeployableEntity(key: 'packages', kind: 'master_data', requires: ['vat']),
    DeployableEntity(
        key: 'accessories', kind: 'master_data', requires: ['vat']),
    DeployableEntity(
        key: 'floor_plan', kind: 'master_data', requires: ['accessories', 'sites']),
    DeployableEntity(key: 'sites', kind: 'master_data'),
    DeployableEntity(key: 'booking_rules', kind: 'configuration'),
    DeployableEntity(key: 'validation_rules', kind: 'configuration'),
    DeployableEntity(key: 'roles', kind: 'configuration'),
    DeployableEntity(key: 'payment_instructions', kind: 'configuration'),
    DeployableEntity(key: 'reminders', kind: 'configuration'),
    DeployableEntity(key: 'document_design', kind: 'reports'),
    DeployableEntity(key: 'document_links', kind: 'configuration'),
    DeployableEntity(key: 'closure_days', kind: 'configuration'),
    DeployableEntity(key: 'invitations', kind: 'configuration'),
    DeployableEntity(key: 'business_kinds', kind: 'configuration'),
    DeployableEntity(key: 'setup_answers', kind: 'configuration'),
    DeployableEntity(key: 'business_settings', kind: 'configuration'),
    DeployableEntity(key: 'units', kind: 'master_data'),
    DeployableEntity(key: 'class_rooms', kind: 'master_data'),
    DeployableEntity(key: 'activities', kind: 'master_data', requires: ['class_rooms']),
    DeployableEntity(key: 'passes', kind: 'master_data', requires: ['vat', 'activities', 'services']),
    DeployableEntity(key: 'item_groups', kind: 'master_data', requires: ['vat', 'units']),
    DeployableEntity(key: 'item_variants', kind: 'master_data', requires: ['vat', 'services']),
    DeployableEntity(key: 'expense_categories', kind: 'master_data'),
    DeployableEntity(key: 'customer_groups', kind: 'master_data'),
    DeployableEntity(key: 'payment_terms', kind: 'master_data'),
    DeployableEntity(key: 'charge_codes', kind: 'master_data', requires: ['vat']),
    DeployableEntity(key: 'guest_passes', kind: 'master_data', requires: ['vat']),
    DeployableEntity(key: 'session_settings', kind: 'master_data'),
    DeployableEntity(key: 'price_rules', kind: 'master_data', requires: ['vat', 'passes', 'class_rooms', 'floor_plan']),
    DeployableEntity(key: 'space_rental', kind: 'master_data', requires: ['vat', 'floor_plan']),
    DeployableEntity(key: 'features', kind: 'configuration'),
  ];

  final List<DeployableEntity> registry;

  /// What the preview answers per entity key (added, changed, removed).
  Map<String, (int, int, int)> diffs = {};

  /// The rows of each part that stay out, as the server lists them in its preview; the deployment answers the same.
  Map<String, List<Map<String, Object?>>> left = {};

  /// What the preview says of the part [e].
  EntityDiff _diffOf(DeployableEntity e) => EntityDiff.fromJson({
        'key': e.key,
        'kind': e.kind,
        'added': diffs[e.key]?.$1 ?? 0,
        'changed': diffs[e.key]?.$2 ?? 0,
        'removed': diffs[e.key]?.$3 ?? 0,
        'items': left[e.key] ?? const <Object?>[],
      });

  /// Every deploy asked, in order.
  final List<({String from, String to, List<String> entities})> deployed = [];
  final List<String> rolledBack = [];
  final List<Deployment> journalRows = [];

  /// The environment of each workspace id the fake knows ('dev'/'prod').
  Map<String, String> environments = {};

  DeploymentDirection _direction(String to) =>
      environments[to] == 'prod'
          ? DeploymentDirection.devToProd
          : DeploymentDirection.prodToDev;

  @override
  Future<List<DeployableEntity>> entities() async => registry;

  @override
  Future<DeploymentPreview> preview(
      String fromWorkspaceId, String toWorkspaceId, List<String> entities) async {
    return DeploymentPreview(
      direction: _direction(toWorkspaceId),
      entries: [
        for (final e in registry)
          if (entities.contains(e.key)) _diffOf(e),
      ],
    );
  }

  @override
  Future<DeploymentOutcome> deploy(
      String fromWorkspaceId, String toWorkspaceId, List<String> entities) async {
    requireDeployments?.call(toWorkspaceId);
    deployed.add((from: fromWorkspaceId, to: toWorkspaceId, entities: entities));
    final id = 'dep-${deployed.length}';
    journalRows.insert(
      0,
      Deployment(
        id: id,
        fromWorkspaceId: fromWorkspaceId,
        toWorkspaceId: toWorkspaceId,
        direction: _direction(toWorkspaceId),
        entities: entities,
        actorName: actor(),
        createdAt: clock().add(Duration(minutes: deployed.length)),
      ),
    );
    return (id: id, refused: [for (final e in registry) if (entities.contains(e.key)) ..._diffOf(e).left]);
  }

  @override
  Future<void> rollback(String deploymentId) async {
    rolledBack.add(deploymentId);
    final i = journalRows.indexWhere((d) => d.id == deploymentId);
    if (i >= 0) {
      final d = journalRows[i];
      journalRows[i] = Deployment(
        id: d.id,
        fromWorkspaceId: d.fromWorkspaceId,
        toWorkspaceId: d.toWorkspaceId,
        direction: d.direction,
        entities: d.entities,
        actorName: d.actorName,
        createdAt: d.createdAt,
        rolledBackAt: clock().add(const Duration(hours: 1)),
      );
    }
  }

  @override
  Future<List<Deployment>> journal(String pairId) async => journalRows;
}
