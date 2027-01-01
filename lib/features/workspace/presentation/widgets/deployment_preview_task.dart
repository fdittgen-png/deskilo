// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/deployment.dart';
import '../../domain/workspace.dart';
import '../../domain/workspace_feature.dart';
import '../feature_names.dart';
import 'configuration_left_list.dart';

/// #4795 -- the preview of a deployment as a short task: what each entity would add, change and remove, the
/// features the target's country does not offer, and Deploy (off when nothing would change).
class DeploymentPreviewTask extends StatelessWidget {
  const DeploymentPreviewTask({
    super.key,
    required this.preview,
    required this.target,
    this.notApplicable = const [],
  });

  final DeploymentPreview preview;
  final Workspace target;

  /// #2454 — features the deployment switches on that the target's country
  /// does not offer: stored as set, not applicable there.
  final List<WorkspaceFeature> notApplicable;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return TaskChoice(
      title: preview.direction == DeploymentDirection.devToProd
          ? (l10n.deploymentPreviewToProd)
          : (l10n.deploymentPreviewToDev),
      content: Column(
        key: const ValueKey('deploy-preview-list'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final e in preview.entries)
            ListTile(
              key: ValueKey('deploy-preview-${e.key}'),
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(deploymentEntityName(l10n, e.key)),
              subtitle: Text(e.isNoop
                  ? (l10n.deploymentNoChange)
                  : '+${e.added} · ~${e.changed} · −${e.removed}'),
            ),
          if (notApplicable.isNotEmpty)
            InlineBanner(
              key: const ValueKey('deploy-preview-not-applicable'),
              icon: Icons.public_off_outlined,
              text: l10n.deploymentFeaturesNotApplicable(
                target.countryCode,
                notApplicable.map((f) => featureName(l10n, f)).join(', '),
              ),
            ),
          if (preview.left.isNotEmpty)
            ConfigurationLeftList(
              key: const ValueKey('deploy-preview-left'),
              refused: preview.left,
              origin: ConfigurationOrigin.template,
            ),
          if (preview.isNoop) ...[
            const FormGap.small(),
            Text(
              l10n.deploymentNothingToDo,
              key: const ValueKey('deploy-preview-noop'),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('deployment-cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('deploy-confirm'),
          onPressed: preview.isNoop
              ? null
              : () => Navigator.of(context).pop(true),
          child: Text(l10n.deploymentConfirm),
        ),
      ],
    );
  }
}

/// #988 — the entity's name in the reader's language; one of a newer server is told as another part, never by its key.
String deploymentEntityName(AppLocalizations l10n, String key) =>
    switch (DeploymentEntity.fromWire(key)) {
      DeploymentEntity.identity => l10n.deployEntityIdentity,
      DeploymentEntity.vat => l10n.deployEntityVat,
      DeploymentEntity.tariffs => l10n.deployEntityTariffs,
      DeploymentEntity.services => l10n.deployEntityServices,
      DeploymentEntity.packages => l10n.biSalesKindPackage,
      DeploymentEntity.accessories => l10n.accessoriesTitle,
      DeploymentEntity.sites => l10n.featureMultiSite,
      DeploymentEntity.floorPlan => l10n.deployEntityFloorPlan,
      DeploymentEntity.bookingRules => l10n.deployEntityBookingRules,
      DeploymentEntity.validationRules => l10n.deployEntityValidationRules,
      DeploymentEntity.roles => l10n.deployEntityRoles,
      DeploymentEntity.paymentInstructions => l10n.deployEntityPaymentInstructions,
      DeploymentEntity.reminders => l10n.deployEntityReminders,
      DeploymentEntity.documentDesign => l10n.deployEntityDocumentDesign,
      DeploymentEntity.documentLinks => l10n.deployEntityDocumentLinks,
      DeploymentEntity.closureDays => l10n.availabilityClosureDays,
      DeploymentEntity.invitations => l10n.deployEntityInvitations,
      DeploymentEntity.numberSequences => l10n.featureNumberSequences,
      DeploymentEntity.lexicon => l10n.wordingTitle,
      DeploymentEntity.features => l10n.deployEntityFeatures,
      DeploymentEntity.branding => l10n.coloursTitle,
      DeploymentEntity.fieldDefinitions => l10n.deployEntityFieldDefinitions,
      DeploymentEntity.workspaceRoles => l10n.deployEntityWorkspaceRoles,
      DeploymentEntity.creditProducts => l10n.deployEntityCreditProducts,
      DeploymentEntity.businessKinds => l10n.settingLabelBusinessKind,
      DeploymentEntity.setupAnswers => l10n.deployEntitySetupAnswers,
      DeploymentEntity.businessSettings => l10n.settingsTitle,
      DeploymentEntity.units => l10n.featureUnitsOfMeasureTitle,
      DeploymentEntity.classRooms => l10n.setupStepTitleSessionRooms,
      DeploymentEntity.activities => l10n.deployEntityActivities,
      DeploymentEntity.passes => l10n.useCataloguePasses,
      DeploymentEntity.itemGroups => l10n.itemGroupsTitle,
      DeploymentEntity.itemVariants => l10n.deployEntityItemVariants,
      DeploymentEntity.expenseCategories => l10n.expenseCategoriesTitle,
      DeploymentEntity.customerGroups => l10n.customerGroupsTitle,
      DeploymentEntity.paymentTerms => l10n.documentTermsLabel,
      DeploymentEntity.chargeCodes => l10n.deployEntityChargeCodes,
      DeploymentEntity.guestPasses => l10n.guestPassesTitle,
      DeploymentEntity.sessionSettings => l10n.deployEntitySessionSettings,
      DeploymentEntity.priceRules => l10n.deployEntityPriceRules,
      DeploymentEntity.spaceRental => l10n.deployEntitySpaceRental,
      DeploymentEntity.numberSequences => l10n.numberSequencesTitle,
      DeploymentEntity.unknown => l10n.deployEntityUnknown,
    };
