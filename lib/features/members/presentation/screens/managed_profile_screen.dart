// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #887 — a managed member's identity, created or edited by an admin
// with THE identity form (PersonalInfoForm): the same fields, in the
// same words, as the person will see in their own settings once they
// claim the profile.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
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
  /// in percent, and what a choice calls.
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

  /// Whether the business books places: only then is there a plan to choose.
  bool get _placesOn => ref
      .read(enabledFeaturesSyncProvider)
      .contains(WorkspaceFeature.placeBooking);

  Future<void> _save(PersonalInfo info) async {
    // #1514 — this form was prefilled from the recording seam.
    if (refusedWhileRecording(context, ref)) return;
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    setState(() => _saving = true);
    String? createdId;
    final repository = ref.read(workspaceRepositoryProvider);
    final editing = widget.memberId;
    final share = _placesOn ? _share : 0;
    final ok = await runGuarded(
      context,
      domain: 'workspace',
      message: 'managed profile save failed',
      errorText:
          l10n.workspaceGenericError,
      action: () async {
        if (editing == null) {
          createdId = await repository.createManagedMember(
            workspace.id,
            info,
            share: share,
          );
        } else {
          await repository.updateManagedIdentity(editing, info);
        }
      },
    );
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
    ref
      ..invalidate(workspaceMembersProvider)
      ..invalidate(memberNamesProvider);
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
        key: ValueKey('managed-form-${widget.memberId}'),
        initial: initial,
        workspaceCountry: workspaceCountry,
        saving: _saving,
        intro: l10n.managedProfileIntro,
        extraSection: widget.memberId == null && _placesOn
            ? widget.planField?.call(
                _share,
                (share) => setState(() => _share = share),
              )
            : null,
        onSave: _save,
      );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    ref.watch(enabledFeaturesSyncProvider); // _placesOn reads it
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            slot,
            // #914 — who may administer this one, once the profile
            // exists to be administered.
            if (existing != null &&
                ref
                    .watch(enabledFeaturesSyncProvider)
                    .contains(WorkspaceFeature.managedProfileAccess))
              ManagedAccessEditor(member: existing),
          ],
        ),
      ),
    );
  }
}
