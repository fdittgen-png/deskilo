// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #887 — a managed member's identity, created or edited by an admin
// with THE identity form (PersonalInfoForm): the same fields, in the
// same words, as the person will see in their own settings once they
// claim the profile.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/backend/open_requests_provider.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/people/already_here.dart';
import '../../../../core/people/same_person.dart';
import '../../../../core/privacy/recording_banner.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/kit/kit_metrics.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../profile/domain/personal_info.dart';
import '../../../profile/presentation/widgets/personal_info_form.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../widgets/managed_access_editor.dart';

/// The page that adds a member without an account or edits one: at a desk the fields with the preview and the plan beside
/// them, on a phone all of it in one column.
class ManagedProfileScreen extends ConsumerStatefulWidget {
  const ManagedProfileScreen({
    super.key,
    this.memberId,
    this.planField,
    this.waitingPlan,
  });

  /// Null creates a new managed member; set edits that one's identity.
  final String? memberId;

  /// Builds the choice of the plan a new person starts with: the chosen share
  /// in percent, and what a choice calls. Null: the business has no plan to ask
  /// for, and the person starts without one.
  final Widget Function(int share, ValueChanged<int> onChanged)? planField;

  /// Reads the share that waits for a decision for a person just created, in
  /// percent; null when their plan holds already or none was chosen.
  final Future<int?> Function(
    WidgetRef ref,
    String workspaceId,
    String memberId,
  )? waitingPlan;

  @override
  ConsumerState<ManagedProfileScreen> createState() =>
      _ManagedProfileScreenState();
}

class _ManagedProfileScreenState extends ConsumerState<ManagedProfileScreen> {
  bool _saving = false;

  /// The plan a new person begins with, in percent; 0 is none.
  int _share = 0;

  /// The question of the form of a new person, which made it and lets go of it; null while somebody is edited.
  AlreadyHere? _here;

  /// Asks who of the business is here already with the facts of the form.
  AlreadyHere _whoIsHere(String workspaceId, PersonFacts Function() facts) => _here = AlreadyHere.within(
    ProviderScope.containerOf(context, listen: false),
    workspaceId: workspaceId,
    facts: facts,
    take: _take,
  );

  /// Opens the record of [hit] in the place of the form, where the role that is missing is added: the page of a member or
  /// of somebody who left, or the record of a customer. The others have none a member is made from.
  VoidCallback? _take(PersonHit hit) {
    final record = switch (hit.kind) {
      PersonHitKind.member || PersonHitKind.formerMember => Routes.member(hit.id),
      PersonHitKind.customer when !hit.archived => Routes.moneyCustomer(hit.id),
      _ => null,
    };
    return record == null ? null : () => context.pushReplacement(record);
  }

  /// Makes the person, once: while the answer is out, the same form sent again, or filled anew, is the same person.
  Future<String> _make(String workspaceId, PersonalInfo info, int share) => ref.read(openRequestsProvider).send(
    ('managed member', workspaceId, info.normalized().toDb(), share),
    (requestId) => ref
        .read(workspaceRepositoryProvider)
        .createManagedMember(workspaceId, info, share: share, requestId: requestId),
  );

  Future<void> _save(PersonalInfo info) async {
    // a second press before the button is drawn disabled would send the form twice
    if (_saving) return;
    // #1514 — this form was prefilled from the recording seam.
    if (refusedWhileRecording(context, ref)) return;
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    setState(() => _saving = true);
    String? createdId;
    final repository = ref.read(workspaceRepositoryProvider);
    final editing = widget.memberId;
    final share = widget.planField == null ? 0 : _share;
    final ok = await runGuarded(
      context,
      domain: 'workspace',
      message: 'managed profile save failed',
      errorText:
          l10n.workspaceGenericError,
      action: () async {
        if (editing == null) {
          createdId = await _make(workspace.id, info, share);
        } else {
          await repository.updateManagedIdentity(editing, info);
        }
      },
    );
    // the save does not wait for it, and stands whatever comes of it
    if (createdId case final id? when ok) unawaited(_here?.saved(PersonHitKind.member, id));
    if (!mounted) return;
    // a plan can wait for somebody's decision: the message then says so
    final waiting = switch (createdId) {
      final id? when ok && share > 0 =>
        await widget.waitingPlan?.call(ref, workspace.id, id),
      _ => null,
    };
    if (!mounted) return;
    setState(() => _saving = false);
    if (!ok) return;
    ref.invalidate(workspaceMembersProvider);
    memberNameReads.forEach(ref.invalidate);
    // #1561 — and the identity itself, or the member page it returns to
    // keeps printing the address that was just replaced.
    if (editing != null) ref.invalidate(managedIdentityProvider(editing));
    AppSnack.success(
      context,
      switch ((editing, waiting)) {
        (null, final asked?) => l10n.managedProfilePlanWaits(
          appFormatOf(context).ratePercent(asked),
        ),
        (null, null) => l10n.managedProfileCreated,
        _ => l10n.managedProfileSaved,
      },
    );
    if (createdId != null) {
      // Straight to the member page: the next step is the handover.
      context.pushReplacement(Routes.member(createdId!));
    } else if (context.canPop()) {
      context.pop();
    }
  }

  /// #1561 — THE form. It seeds its controllers in `initState`, and
  /// `update_managed_identity` (0161) replaces the whole stored row, so
  /// it is built only once [initial] is the identity being edited: a
  /// form opened on `PersonalInfo.empty` while the read is in flight
  /// saves blanks over a complete identity.
  Widget _form(
    AppLocalizations l10n,
    PersonalInfo initial,
    String workspaceCountry,
  ) =>
      PersonalInfoForm(
        managed: true,
        // the form of a new person starts again once the business is read: only then can it ask and propose the country
        key: ValueKey('managed-form-${widget.memberId ?? ref.watch(currentWorkspaceProvider).value?.id}'),
        initial: initial,
        workspaceCountry: workspaceCountry,
        saving: _saving,
        intro: l10n.managedProfileIntro,
        layout: PersonalInfoLayout.beside,
        extraSection: widget.memberId == null
            ? widget.planField?.call(
                _share,
                (share) => setState(() => _share = share),
              )
            : null,
        whoIsHere: switch (ref.watch(currentWorkspaceProvider).value?.id) {
          final id? when widget.memberId == null => (facts) => _whoIsHere(id, facts),
          _ => null,
        },
        onSave: _save,
      );

  /// [children] one under the other in the width the form takes of the room this page is given.
  Widget _measured(List<Widget> children) => LayoutBuilder(
    builder: (context, box) => Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: PersonalInfoLayout.widthIn(box.maxWidth)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final members = ref.watch(workspaceMembersProvider).value ?? const [];
    final existing = members.where((m) => m.id == widget.memberId).firstOrNull;
    final workspaceCountry =
        ref.watch(currentWorkspaceProvider).value?.countryCode ?? '';
    final editing = widget.memberId;
    // #915 — the identity comes from behind the access rule; #1561 — and
    // which answer the rule gave decides what this screen offers at all.
    final read =
        editing == null ? null : ref.watch(managedIdentityProvider(editing));
    final value = read?.value;
    final Widget slot;
    if (read == null) {
      slot = _form(l10n, PersonalInfo.empty, workspaceCountry);
    } else if (read.hasError && !read.isLoading) {
      // A known refusal says so; anything else is a fault worth retrying.
      slot = ReadFailureBanner(
        error: read.error!,
        refusal: knownRefusalText(l10n, read.error!),
        onRetry: () => ref.invalidate(managedIdentityProvider(editing!)),
      );
    } else if (value == null) {
      slot = const SizedBox(height: KitMetrics.loadingSlot, child: LoadingView());
    } else if (value.refused) {
      slot = InlineBanner(
        icon: Icons.lock_outline,
        text: l10n.refusalPermission,
      );
    } else {
      slot = _form(l10n, value.identity, workspaceCountry);
    }
    return Scaffold(
      appBar: pageBar(context,
        title: l10n.managedProfileTitle,
      ),
      body: SingleChildScrollView(
        padding: AppSpacing.gutterAll,
        child: _measured([
          slot,
          // #914 — who may administer this one, once the profile
          // exists to be administered.
          if (existing != null &&
              ref
                  .watch(enabledFeaturesSyncProvider)
                  .contains(WorkspaceFeature.managedProfileAccess)) ...[
            const SizedBox(height: AppSpacing.md),
            // each of its choices is saved by itself, not by the form's Save above the line
            const Divider(),
            ManagedAccessEditor(member: existing),
          ],
        ]),
      ),
    );
  }
}
