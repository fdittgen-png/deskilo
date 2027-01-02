// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Leaving one business and erasing the person's data there: the row that names it, the question, the request.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/help_row.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../core/ui/row_sign.dart';
import '../../../auth/providers/sign_out.dart';
import '../../application/rights_requests.dart';
import '../../domain/rights_request.dart' show ErasurePreview;
import '../../providers/profile_providers.dart';
import 'erasure_preview_view.dart';

/// The row that leaves the business [id] and erases the person's data there: closed for its owner, who hands it over first.
class PrivacyEraseTile extends ConsumerStatefulWidget {
  const PrivacyEraseTile({super.key, required this.id, required this.name, this.left = false});

  /// The business the request goes to, whichever one is open.
  final String id;

  /// What the row and the question call it.
  final String name;

  /// Whether the person has left it already: the erasure then changes nothing about where they are in the app.
  final bool left;

  @override
  ConsumerState<PrivacyEraseTile> createState() => _PrivacyEraseTileState();
}

/// The row's state: at most one question at a time.
class _PrivacyEraseTileState extends ConsumerState<PrivacyEraseTile> {
  /// A question is being prepared or asked: a second tap opens nothing.
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final error = Theme.of(context).colorScheme.error;
    final owns = ref.watch(ownsBusinessProvider(widget.id));
    final isOwner = owns.value ?? false;
    // Closed until the ownership is read. A read that failed takes nobody's right away: the server refuses an owner.
    final closed = owns.value ?? owns.isLoading;
    return ListTile(
      key: ValueKey(widget.left ? 'privacy-erase-left-${widget.id}' : 'privacy-erase'),
      leading: RowSign(Icons.person_remove_outlined, color: error),
      // #1185 — the destructive row keeps its error colour AND the help symbol where the other rows have theirs
      title: Text(
        widget.left ? l10n.privacyEraseLeft(widget.name) : l10n.privacyEraseNamed(widget.name),
        style: TextStyle(color: error),
      ),
      trailing: HelpColumn(topic: l10n.helpHintPrivacyTopic, anchor: HelpAnchor.privacyErase),
      // who has left ends no membership any more: the row says all of it
      subtitle: widget.left ? null : Text(isOwner ? l10n.privacyEraseOwner : l10n.privacyEraseHint),
      enabled: !closed,
      onTap: closed || _busy ? null : _erase,
    );
  }

  /// Asks once, however often the row is tapped.
  Future<void> _erase() async {
    // Two taps in one frame both arrive before the row is rebuilt without its action.
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _ask();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The question with what goes and what stays, then the request and the device; after it the page about the businesses that
  /// remain, or the way out.
  Future<void> _ask() async {
    final l10n = context.l10n;
    // Held for the whole act: another choice on the page meanwhile changes neither the question nor the request.
    final PrivacyEraseTile(:id, :name, :left) = widget;
    // #1915 — say what goes and what stays before anything is asked.
    final preview = await previewErasureOrNull(ref, id);
    if (!mounted) return;
    final confirmed = await showAppDialog<bool>(
      context: context,
      // An irreversible question is closed by Cancel, never by a stray tap beside it.
      barrierDismissible: false,
      builder: (_) =>
          _EraseQuestion(spaceName: name, preview: preview),
    );
    if (confirmed != true || !mounted) return;
    // Asked before the request: afterwards the lists no longer name the business.
    final stays = left || ref.read(goesOnAfterLeavingProvider(id));
    final erase = prepareErasure(ref, id), lists = SavedTables(ref, const ['members', 'workspaces']);
    final ok = await runGuarded(
      context,
      domain: 'privacy',
      message: 'erase my membership failed',
      errorText: l10n.privacyEraseFailed(name),
      action: erase,
    );
    if (!ok) return;
    // Read again even if the page was closed meanwhile: the business they left stands on no list.
    if (stays) unawaited(lists.refresh());
    if (!mounted) return;
    if (left) ref.invalidate(myLeftBusinessesProvider);
    AppSnack.success(context, l10n.privacyErasedIn(name));
    if (stays) return;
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
            AppTextField(
              key: const ValueKey('privacy-erase-phrase'),
              controller: _phrase,
              autofocus: true,
              label: l10n.privacyErasePhraseLabel,
              hint: phrase,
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
