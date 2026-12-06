// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4661 -- leaving a space and being erased from it: one question per tap, asked with the space named and what
// stays, confirmed only by typing the phrase exactly. A phrase typed wrong keeps the question open; nothing is
// sent until it matches. Erasure is offered whatever the member-data export says: the server asks only the
// workspace's self-service setting, and a member it refuses is told to file a rights request.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../auth/providers/sign_out.dart';
import '../../../calendar/providers/calendar_providers.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../application/rights_requests.dart';
import '../../domain/rights_request.dart' show ErasurePreview;
import 'erasure_preview_view.dart';

/// The erase row of the privacy page: disabled for the owner, who hands the space over first.
class PrivacyEraseTile extends ConsumerStatefulWidget {
  const PrivacyEraseTile({super.key});

  @override
  ConsumerState<PrivacyEraseTile> createState() => _PrivacyEraseTileState();
}

class _PrivacyEraseTileState extends ConsumerState<PrivacyEraseTile> {
  /// A question is being prepared or asked: a second tap opens nothing.
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final error = Theme.of(context).colorScheme.error;
    final isOwner = ref.watch(myMemberProvider).value?.isOwner ?? false;
    return ListTile(
      key: const ValueKey('privacy-erase'),
      leading: Icon(Icons.person_remove_outlined, color: error),
      // #1185 — the destructive row keeps its error colour AND the shared title widget.
      title: HelpDotTitle(
        l10n.privacyErase,
        l10n.helpHintPrivacyTopic,
        anchor: HelpAnchor.privacyErase,
        style: TextStyle(color: error),
      ),
      subtitle: Text(isOwner ? l10n.privacyEraseOwner : l10n.privacyEraseHint),
      enabled: !isOwner,
      onTap: isOwner || _busy ? null : _erase,
    );
  }

  Future<void> _erase() async {
    setState(() => _busy = true);
    try {
      await _ask();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _ask() async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    // #1915 — say what goes and what stays before anything is asked.
    final preview = await previewErasureOrNull(ref, workspace.id);
    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) =>
          _EraseQuestion(spaceName: workspace.name, preview: preview),
    );
    if (confirmed != true || !mounted) return;
    final ok = await runGuarded(
      context,
      domain: 'privacy',
      message: 'erase my membership failed',
      errorText: l10n.workspaceGenericError,
      action: () =>
          ref.read(calendarRepositoryProvider).eraseMyMembership(workspace.id),
    );
    if (!ok || !mounted) return;
    AppSnack.success(context, l10n.privacyErasedIn(workspace.name));
    await signOutAndForget(ref);
    if (mounted) context.go(Routes.auth);
  }
}

/// The irreversible question, typed like the workspace reset: its confirm is offered only once the phrase matches.
class _EraseQuestion extends StatefulWidget {
  const _EraseQuestion({required this.spaceName, required this.preview});

  final String spaceName;
  final ErasurePreview? preview;

  @override
  State<_EraseQuestion> createState() => _EraseQuestionState();
}

class _EraseQuestionState extends State<_EraseQuestion> {
  final _phrase = TextEditingController();

  @override
  void dispose() {
    _phrase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final phrase = l10n.privacyEraseConfirmPhrase;
    return AlertDialog(
      title: Text(l10n.privacyErase),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // #2558 — the one space this erases, by name: not the account, not the person's other spaces.
            Text(
              l10n.privacyEraseTarget(widget.spaceName),
              key: const ValueKey('privacy-erase-target'),
            ),
            const SizedBox(height: AppSpacing.md),
            if (widget.preview case final preview?) ...[
              ErasurePreviewView(preview: preview),
              const SizedBox(height: AppSpacing.md),
            ],
            Text(l10n.privacyEraseConfirmHint(phrase)),
            const SizedBox(height: AppSpacing.md),
            TextField(
              key: const ValueKey('privacy-erase-phrase'),
              controller: _phrase,
              autofocus: true,
              decoration: InputDecoration(
                labelText: l10n.privacyErasePhraseLabel,
                hintText: phrase,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('privacy-erase-cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        ValueListenableBuilder(
          valueListenable: _phrase,
          builder: (context, value, _) => FilledButton(
            key: const ValueKey('privacy-erase-confirm'),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: value.text.trim() == phrase
                ? () => Navigator.of(context).pop(true)
                : null,
            child: Text(l10n.privacyEraseConfirmButton),
          ),
        ),
      ],
    );
  }
}
