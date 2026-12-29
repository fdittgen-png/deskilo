// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of the new server for whoever was a member on the old one: one field for the code, the answer in words, and the way into the
// business. No function closes it: the person is a member of nothing here yet, so no business can have switched it on.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/business_rest_refusals.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/adaptive/page_measure.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/inline_banner.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/domain/business_move_people.dart';
import '../../workspace/presentation/onboarding_handoff.dart';
import '../../workspace/presentation/widgets/ended_access.dart';
import '../providers/business_people_providers.dart';

/// "I was a member before": takes the own member record with the code of the old server.
class MemberBeforeScreen extends ConsumerStatefulWidget {
  const MemberBeforeScreen({super.key});

  @override
  ConsumerState<MemberBeforeScreen> createState() => _MemberBeforeScreenState();
}

class _MemberBeforeScreenState extends ConsumerState<MemberBeforeScreen> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  MoveConfirmed? _confirmed;
  String? _problem;

  /// Whether the last code was a wrong one: then the page says how they are counted.
  bool _wrong = false;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  /// What a refused code means for the person.
  String _refusal(AppLocalizations l10n, MoveRefused refused) {
    return moveCodeRefusalText(l10n, refused.code, refused.details) ?? l10n.memberBeforeFailed;
  }

  /// Sends the code and shows the answer.
  Future<void> _confirm() async {
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
    final l10n = context.l10n;
    setState(() {
      _busy = true;
      _problem = null;
      _wrong = false;
    });
    MoveAnswer? answer;
    final failed = await guardSave(
      domain: 'workspace',
      message: 'code of the old server not confirmed',
      action: () async => answer = await ref.read(confirmMoveCodeProvider)(_code.text.trim()),
      problem: (_) => l10n.memberBeforeFailed,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      switch (answer) {
        case final MoveConfirmed confirmed:
          _confirmed = confirmed;
          _code.clear();
        case final MoveRefused refused:
          _problem = _refusal(l10n, refused);
          _wrong = refused.code == DkCode.dkr28;
        case null:
          _problem = failed;
      }
    });
  }

  /// Opens the business as after an accepted invitation.
  Future<void> _open(String workspaceId) async {
    if (_busy) return;
    final l10n = context.l10n;
    setState(() {
      _busy = true;
      _problem = null;
    });
    final opened = await runOnboardingAction(context: context, ref: ref, action: () async => workspaceId);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!opened) _problem = l10n.memberBeforeFailed;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.memberBeforeTitle,
        leading: BackButton(key: const ValueKey('member-before-back'), onPressed: () => context.go(Routes.onboardingJoin)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Center(
          child: FormColumn(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.md,
              children: [
                const EndedAccess(),
                if (_problem case final problem?)
                  Semantics(
                    liveRegion: true,
                    child: InlineBanner(key: const ValueKey('member-before-problem'), icon: Icons.error_outline, text: problem),
                  ),
                if (_wrong) Text(l10n.memberBeforeTries, key: const ValueKey('member-before-tries')),
                if (_confirmed case final confirmed?) ..._done(l10n, confirmed) else ..._ask(l10n),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// What the page is for, the field and its button.
  List<Widget> _ask(AppLocalizations l10n) => [
    Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(l10n.memberBeforeIntro(l10n.businessMovedCodeShow))),
        HelpDot(l10n.memberBeforeTitle, anchor: HelpAnchor.memberBefore),
      ],
    ),
    Form(
      key: _form,
      child: AppTextField(
        key: const ValueKey('member-before-code'),
        controller: _code,
        label: l10n.memberBeforeField,
        helper: l10n.memberBeforeHelp,
        validator: (text) => (text ?? '').trim().isEmpty ? l10n.memberBeforeMissing : null,
      ),
    ),
    FilledButton(
      key: const ValueKey('member-before-confirm'),
      onPressed: _busy ? null : _confirm,
      child: Text(l10n.memberBeforeConfirm),
    ),
  ];

  /// The business the person is a member of again, and the button into it.
  List<Widget> _done(AppLocalizations l10n, MoveConfirmed confirmed) => [
    Semantics(
      liveRegion: true,
      child: Text(
        l10n.memberBeforeConfirmed(confirmed.name),
        key: const ValueKey('member-before-confirmed'),
        style: Theme.of(context).textTheme.titleMedium,
      ),
    ),
    if (confirmed.waits) Text(l10n.memberBeforeWaits, key: const ValueKey('member-before-waits')),
    FilledButton(
      key: const ValueKey('member-before-open'),
      onPressed: _busy ? null : () => _open(confirmed.workspaceId),
      child: Text(l10n.memberBeforeOpen),
    ),
  ];
}
