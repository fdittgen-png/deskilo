// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The own code of a member of a business that has moved, shown when they ask for it. It lives in this widget and goes with it.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../workspace/domain/business_move.dart';
import '../../../workspace/providers/move_server_providers.dart';
import '../../providers/business_people_providers.dart';

/// The [code] in groups of four, as a person reads and types it.
String codeInGroups(String code) => [
  for (var i = 0; i < code.length; i += 4) code.substring(i, i + 4 > code.length ? code.length : i + 4),
].join(' ');

/// The button that asks for the own code, then the code and what to do with it.
class MovedCode extends ConsumerStatefulWidget {
  const MovedCode(this.of, {super.key});

  /// Where the business went, with the server that said so: only it gives the code out.
  final ServerRead<BusinessMoved?> of;

  @override
  ConsumerState<MovedCode> createState() => _MovedCodeState();
}

class _MovedCodeState extends ConsumerState<MovedCode> {
  String? _code;
  String? _problem;
  bool _asking = false;

  /// Asks the server for the code of the person.
  Future<void> _show() async {
    final l10n = context.l10n;
    final of = widget.of;
    setState(() => _asking = true);
    String? code;
    final problem = await guardSave(
      domain: 'instance',
      message: 'own code of the move not read',
      action: () async => code = await ref.read(readMoveCodeProvider)(of),
      problem: (error) => knownRefusalText(l10n, error) ?? l10n.businessMovedCodeFailed,
    );
    if (!mounted) return;
    setState(() {
      _asking = false;
      _code = code;
      _problem = problem;
    });
  }

  /// Puts the code on the clipboard and says so, without saying the code.
  Future<void> _copy(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) AppSnack.success(context, context.l10n.kitCopied);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final code = _code;
    if (code == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.sm,
        children: [
          FilledButton(
            key: const ValueKey('business-moved-code-show'),
            onPressed: _asking ? null : _show,
            child: Text(l10n.businessMovedCodeShow),
          ),
          if (_problem case final problem?)
            InlineBanner(key: const ValueKey('business-moved-code-problem'), icon: Icons.error_outline, text: problem),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.sm,
      children: [
        SelectableText(
          codeInGroups(code),
          key: const ValueKey('business-moved-code'),
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        Text(l10n.businessMovedCodeMeans(l10n.memberBeforeTitle)),
        OutlinedButton.icon(
          key: const ValueKey('business-moved-code-copy'),
          onPressed: () => _copy(code),
          icon: const Icon(Icons.copy_outlined),
          label: Text(l10n.businessMovedCodeCopy),
        ),
      ],
    );
  }
}
