// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person ends at a business, each act with its question and its command: leaving a membership, giving back an
// access to invoices, taking the business out of the chosen places of a part. The spaces list and the detail of a
// business open the same act.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_snack.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/business_capacities.dart';
import '../domain/personal_workspace_refs.dart';
import '../domain/visibility.dart';
import '../providers/business_capacities_provider.dart';
import '../providers/me_money_ports.dart';
import '../providers/me_providers.dart';
import 'end_question.dart';
import 'visibility_editing.dart';
import 'visibility_flow.dart';
import 'visibility_labels.dart';

/// [choice] without the place [networkId]; with no place left, nobody but the person.
FieldAudience _without(FieldAudience choice, String networkId) {
  final left = {...choice.workspaces}..remove(networkId);
  return left.isEmpty
      ? const FieldAudience(VisibilityAudience.nobody)
      : FieldAudience(VisibilityAudience.chosenSpaces, left);
}

/// Whether [networkId] is one of the chosen places of [choice].
bool isChosenFor(FieldAudience choice, String networkId) =>
    choice.audience == VisibilityAudience.chosenSpaces && choice.workspaces.contains(networkId);

/// The acts that end one thing between me and a business, each behind its question, for the page or peek that holds this
/// reader.
class EndingActs {
  const EndingActs(this._ref);

  final WidgetRef _ref;

  /// Asks, then leaves the workspace [id] called [name]; owners must hand it over first.
  Future<void> leave(
    BuildContext context, {
    required String id,
    required String name,
    required bool isOwner,
  }) async {
    final l10n = context.l10n;
    // The container outlives this page: the lists are refreshed whether or not the page is still there once the server
    // has answered.
    final container = ProviderScope.containerOf(context);
    final confirmed = await askToEnd(
      context,
      id: 'me-leave',
      businessId: id,
      title: l10n.meLeaveTitle(name),
      body: [l10n.meLeaveBody],
      action: l10n.meLeaveAction,
    );
    if (!confirmed || !context.mounted) return;
    final ok = await runGuarded(
      context,
      domain: 'me',
      message: 'leave space failed',
      errorText: l10n.meLeaveFailed,
      action: () => _ref.read(meActionsProvider).leave(id, isOwner: isOwner),
    );
    if (!ok) return;
    container
      ..invalidate(myWorkspacesProvider)
      ..invalidate(myMembershipsProvider)
      ..invalidate(personalWorkspaceRefsProvider)
      ..invalidate(businessCapacitiesProvider);
    if (!context.mounted) return;
    AppSnack.success(context, l10n.meLeaveDone(name));
  }

  /// Asks, then gives back the access [grant] to the invoices of [business].
  Future<void> endBilling(
    BuildContext context, {
    required KnowingBusiness business,
    required BillingAccessSource grant,
  }) async {
    final l10n = context.l10n;
    final name = business.name ?? l10n.meRefUnnamed;
    final container = ProviderScope.containerOf(context);
    final confirmed = await askToEnd(
      context,
      id: 'me-end-billing',
      businessId: business.workspaceId,
      title: l10n.meEndBillingTitle(name),
      body: [l10n.meEndBillingBody],
      action: l10n.meEndBillingAction,
    );
    if (!confirmed || !context.mounted) return;
    final ended = await _ref.read(endBillingAccessProvider)(grant.grantId);
    // Read again after a failure too: an answer lost on the way back may have ended the access.
    container
      ..invalidate(personalWorkspaceRefsProvider)
      ..invalidate(businessCapacitiesProvider);
    if (!context.mounted) return;
    if (ended) {
      AppSnack.success(context, l10n.meEndBillingDone(name));
    } else {
      AppSnack.error(context, l10n.meEndBillingFailed);
    }
  }

  /// Asks, then takes [business] ([networkId] among the chosen places) out of [field], through the checked save every
  /// "who sees me" editor uses.
  Future<void> takeOut(
    BuildContext context, {
    required KnowingBusiness business,
    required String networkId,
    required VisibilityField field,
    required MyVisibility visibility,
  }) async {
    final l10n = context.l10n;
    final name = business.name ?? l10n.meRefUnnamed;
    final current = visibility.of(field);
    final confirmed = await askToEnd(
      context,
      id: 'me-take-out',
      businessId: business.workspaceId,
      title: l10n.meTakeOutTitle(name, visibilityFieldLabel(l10n, field)),
      body: [
        l10n.meTakeOutBody(name),
        if (current.workspaces.length == 1) l10n.meTakeOutLast,
        if (field == VisibilityField.identity) l10n.meAudienceAlways,
      ],
      action: l10n.meTakeOutAction,
    );
    if (!confirmed || !context.mounted) return;
    var asked = false;
    await chooseAudience(
      context,
      field: field,
      current: current,
      pick: (_) async {
        if (!asked) {
          asked = true;
          return _without(current, networkId);
        }
        // Changed meanwhile and reviewed: the place goes out of what is saved now, not out of what was read before.
        final now = (await _ref.read(myVisibilityProvider.future)).of(field);
        return isChosenFor(now, networkId) ? _without(now, networkId) : null;
      },
      save: (picked, expected) =>
          VisibilityEditing(_ref).save(context, field, visibility.withField(field, expected), picked),
    );
  }
}
