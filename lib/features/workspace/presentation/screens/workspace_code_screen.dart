// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/backend/backend_settings.dart';
import '../../../../core/demo/demo_entry.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../core/ui/qr_png.dart';
import '../../domain/invite_uri.dart';
import '../../providers/workspace_providers.dart';
import '../widgets/invite_sheet.dart';

/// Owner surface (#88): role-scoped invites. Every invite is bound to a
/// role — the member QR carries the workspace ID, the admin QR its own
/// secret code — and there is deliberately no owner invite: ownership is
/// only granted by an owner in Members & plans.
class WorkspaceCodeScreen extends ConsumerStatefulWidget {
  const WorkspaceCodeScreen({super.key});

  @override
  ConsumerState<WorkspaceCodeScreen> createState() =>
      _WorkspaceCodeScreenState();
}

class _WorkspaceCodeScreenState extends ConsumerState<WorkspaceCodeScreen> {
  InviteRole _role = InviteRole.user;

  /// The personal admin invitation minted for THIS screen visit (#319).
  /// Single-use on the server, so the segment mints one on first entry
  /// and the owner mints another per additional admin.
  String? _adminCode;
  bool _minting = false;

  Future<void> _mintAdminCode() async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null || _minting) return;
    setState(() => _minting = true);
    String? code;
    final ok = await runGuarded(
      context,
      domain: 'workspace',
      message: 'create admin invitation failed',
      errorText: l10n.inviteCreateFailed,
      action: () async {
        code = await ref
            .read(workspaceRepositoryProvider)
            .createInvitation(workspace.id, isAdmin: true);
      },
    );
    if (!mounted) return;
    setState(() {
      _minting = false;
      if (ok) _adminCode = code;
    });
  }

  Future<void> _editCode(BuildContext context) async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    final controller = TextEditingController(text: workspace.inviteCode);
    final code = await showAppDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.workspaceCodeEdit),
        content: AppTextField(
          controller: controller,
          autofocus: true,
          maxLength: TextLimits.inviteCode,
          textCapitalization: TextCapitalization.characters,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp('[a-zA-Z0-9]')),
          ],
          label: l10n.workspaceCodeLabel,
          helper: l10n.workspaceCodeHint,
          help: HelpDot(l10n.helpTopicWorkspaceId,
            anchor: HelpAnchor.workspaceCode,
          ),
        ),
        actions: [
          TextButton(
            key: const ValueKey('workspace-code-cancel'),
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            key: const ValueKey('workspace-code-save'),
            onPressed: () =>
                Navigator.of(context).pop(controller.text.trim()),
            child: Text(l10n.commonSave),
          ),
        ],
      ),
    );
    if (code == null || code.isEmpty || !context.mounted) return;
    if (!await runGuarded(
      context,
      domain: 'workspace',
      message: 'set workspace code failed',
      errorText: l10n.workspaceCodeRejected,
      action: () => ref
          .read(workspaceRepositoryProvider)
          .setWorkspaceCode(workspace.id, code),
    )) {
      return;
    }
    ref.invalidate(myWorkspacesProvider);
  }

  /// Renders the QR as a PNG and hands it to the system share sheet —
  /// coworking owners print it or pin it to the wall (#112).
  Future<void> _sharePng(
    BuildContext context,
    String code,
    String payload,
  ) async {
    final l10n = context.l10n;
    if (!await runGuarded(
      context,
      domain: 'workspace',
      message: 'QR share failed',
      errorText: l10n.workspaceGenericError,
      action: () async {
          final bytes = await buildQrPng(payload);
          await SharePlus.instance.share(
            ShareParams(
              files: [
                XFile.fromData(bytes, mimeType: 'image/png'),
              ],
              fileNameOverrides: ['deskilo-$code.png'],
            ),
          );
      },
    )) {
      return;
    }
  }

  /// The invitation the QR carries: it names the server it leads to.
  /// Null while the code or that server is not known.
  static String? _payloadOf(String? code, InviteRole role, AsyncValue<BackendEndpoint> server) {
    final target = server.settled;
    return code == null || target == null ? null : InviteUriCodec.encode(code: code, role: role, target: target);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final isOwner = ref.watch(myMemberProvider).value?.actsAsOwner ?? false;

    if (workspace == null) {
      return Scaffold(
        appBar: pageBar(context,
          title: l10n.workspaceCodeTitle,
        ),
        body: const LoadingView(),
      );
    }

    final isAdminInvite = _role == InviteRole.admin && isOwner;
    final demo = ref.watch(demoEntryProvider);
    final code = isAdminInvite ? _adminCode : workspace.inviteCode;
    // the server the business lives on; until it is known there is no code to show
    final server = ref.watch(businessServerProvider(workspace.id));
    final payload = _payloadOf(code, isAdminInvite ? InviteRole.admin : InviteRole.user, server);

    return Scaffold(
      appBar: pageBar(context,
        title: l10n.workspaceCodeTitle,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: AppSpacing.xlAll,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                workspace.name,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              // The invite is always role-bound; there is no role-less QR
              // and no owner segment by design.
              if (isOwner) ...[
                const SizedBox(height: AppSpacing.lg),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: _RoleChoice(
                        key: const ValueKey('workspace-code-role'),
                        role: _role,
                        onRole: (role) {
                          setState(() => _role = role);
                          if (role == InviteRole.admin && _adminCode == null) unawaited(_mintAdminCode());
                        },
                      ),
                    ),
                    HelpDot(l10n.helpTopicWorkspaceId,
                      anchor: HelpAnchor.workspaceCode,
                    ),
                  ],
                ),
              ],
              const SizedBox(height: AppSpacing.xl),
              if (code == null || payload == null) ...[
                // Admin segment while the personal code is minted (or
                // after a failed mint — the retry button re-mints).
                _WithoutCode(business: workspace.id, server: server, minting: _minting, onMint: _mintAdminCode), // recorder-key-exempt: its buttons carry admin-invite-retry and business-server-retry
              ] else ...[
              _CodeImage(demo: demo, payload: payload),
              const SizedBox(height: AppSpacing.xl),
              // Selectable so the owner can copy the ID with a long
              // press too, not only via the Copy button.
              SelectableText(
                code,
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .headlineSmall
                    ?.copyWith(letterSpacing: 3),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                isAdminInvite
                    ? (l10n.inviteAdminExplainer)
                    : (l10n.workspaceCodeExplainer),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.lg),
              // #4879 -- the two buttons wrap on a phone instead of running past its edge
              Wrap(
                alignment: WrapAlignment.center,
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.sm,
                children: [
                  OutlinedButton.icon(
                    key: const ValueKey('workspace-code-copied'),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: code));
                      if (!context.mounted) return;
                      AppSnack.success(
                        context,
                        l10n.workspaceCodeCopied,
                      );
                    },
                    icon: const Icon(Icons.copy),
                    label: Text(
                      l10n.workspaceCodeCopy,
                    ),
                  ),
                  if (!isAdminInvite) ...[
                    FilledButton.icon(
                      key: const ValueKey('workspace-code-edit'),
                      onPressed: () => _editCode(context),
                      icon: const Icon(Icons.edit),
                      label: Text(
                        l10n.workspaceCodeEdit,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              _ShareImageButton(demo: demo, onPressed: () => _sharePng(context, code, payload)), // recorder-key-exempt: its button carries workspace-code-share-png
              if (isAdminInvite) ...[
                const SizedBox(height: AppSpacing.md),
                // Each admin invitation is single-use — mint the next
                // one right here for the next person.
                OutlinedButton.icon(
                  key: const ValueKey('admin-invite-new'),
                  onPressed: _minting ? null : _mintAdminCode,
                  icon: const Icon(Icons.refresh),
                  label: Text(l10n.inviteAdminNewCode),
                ),
              ],
              ],
              const SizedBox(height: AppSpacing.md),
              // Personal invitation (0049): a ready-made explanation of
              // download → account → join, over WhatsApp, SMS, or any
              // share target, in the invitee's language.
              FilledButton.tonalIcon(
                key: const ValueKey('invite-someone'),
                onPressed: () => showInviteSheet(
                  context,
                  workspace: workspace,
                  role:
                      isAdminInvite ? InviteRole.admin : InviteRole.user,
                ),
                icon: const Icon(Icons.person_add_alt),
                label: Text(l10n.inviteSectionTitle),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                l10n.inviteOwnerNote,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.outline,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// #4879 -- the code's QR code; in the Demo, whose code exists nowhere else, a sentence in its place: no QR code names
/// a server with it.
class _CodeImage extends StatelessWidget {
  const _CodeImage({required this.demo, required this.payload});

  final bool demo;
  final String payload;

  @override
  Widget build(BuildContext context) => demo
      ? Text(
          key: const ValueKey('workspace-code-demo-no-qr'),
          context.l10n.workspaceCodeDemoNoQr,
          textAlign: TextAlign.center,
        )
      : Container(
          color: Colors.white,
          padding: AppSpacing.lgAll,
          child: QrImageView(
            data: payload,
            // The invite URL doubles as the screen-reader description -- it names the role the QR grants.
            semanticsLabel: payload,
            size: 240,
          ),
        );
}

/// #4879 -- the QR code shared as an image; none in the Demo.
class _ShareImageButton extends StatelessWidget {
  const _ShareImageButton({required this.demo, required this.onPressed});

  final bool demo;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => demo
      ? const SizedBox.shrink()
      : OutlinedButton.icon(
          key: const ValueKey('workspace-code-share-png'),
          onPressed: onPressed,
          icon: const Icon(Icons.image_outlined),
          label: Text(context.l10n.workspaceCodeSharePng),
        );
}

/// What stands in the place of the QR while there is none: why the server of
/// the business is not known, the wait for it or for the personal code, or the
/// way to ask for that code again.
class _WithoutCode extends ConsumerWidget {
  const _WithoutCode({required this.business, required this.server, required this.minting, required this.onMint});

  final String business;
  final AsyncValue<BackendEndpoint> server;
  final bool minting;
  final VoidCallback onMint;

  @override
  Widget build(BuildContext context, WidgetRef ref) => SizedBox(
    height: 240,
    child: Center(
      child: AsyncReadBody.part(
        value: server,
        retryKey: const ValueKey('business-server-retry'),
        onRetry: () => readBusinessServerAgain(ref, business),
        data: (_) => minting
            ? const LoadingView()
            : OutlinedButton.icon(
                key: const ValueKey('admin-invite-retry'),
                onPressed: onMint,
                icon: const Icon(Icons.refresh),
                label: Text(context.l10n.inviteAdminNewCode),
              ),
      ),
    ),
  );
}

/// Whom the code invites: a member, or one more administrator.
class _RoleChoice extends StatelessWidget {
  const _RoleChoice({required this.role, required this.onRole, super.key});

  /// The role the code shown stands for.
  final InviteRole role;
  final ValueChanged<InviteRole> onRole;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SegmentedButton<InviteRole>(
      // one under the other on a phone: half its width breaks the longer name
      direction: WindowClass.of(context) == WindowClass.compact ? Axis.vertical : Axis.horizontal,
      segments: [
        ButtonSegment(
          value: InviteRole.user,
          icon: const Icon(Icons.person_outline),
          label: Text(l10n.inviteRoleMember),
        ),
        ButtonSegment(
          value: InviteRole.admin,
          icon: const Icon(Icons.shield_outlined),
          label: Text(l10n.inviteRoleAdmin),
        ),
      ],
      selected: {role},
      onSelectionChanged: (selection) => onRole(selection.first),
    );
  }
}
