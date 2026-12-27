// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A workspace's symbol: one or two letters on a colour, in the rounded square
// every business stands in, never the circle of a person. The pair is unique across workspaces; when it is taken the
// owner is told to pick another colour or use a photo instead.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/kit_metrics.dart';
import '../../../../core/ui/me_kit/business_icon.dart';
import '../../../../core/ui/me_kit/me_face.dart';
import '../../application/workspace_symbol.dart';
import '../../domain/workspace_branding.dart';
import '../../providers/workspace_providers.dart';
import '../../providers/workspace_symbol_provider.dart';

class SymbolEditor extends ConsumerStatefulWidget {
  const SymbolEditor({super.key, required this.workspaceId});
  final String workspaceId;

  @override
  ConsumerState<SymbolEditor> createState() => _SymbolEditorState();
}

class _SymbolEditorState extends ConsumerState<SymbolEditor> {
  final _text = TextEditingController();
  String _colour = symbolColours.first;
  bool _seeded = false;
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _run(Future<SymbolOutcome> Function(WorkspaceSymbols) act) async {
    final l10n = context.l10n;
    final symbols = ref.read(workspaceSymbolsProvider);
    setState(() => _busy = true);
    SymbolOutcome? outcome;
    final ok = await runGuarded(
      context,
      domain: 'workspace',
      message: 'workspace symbol save failed',
      errorText: l10n.symbolSaveFailed,
      action: () async => outcome = await act(symbols),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    switch (outcome) {
      case SymbolOutcome.malformed:
        AppSnack.error(
            context,
            l10n.symbolLettersRule);
      case SymbolOutcome.taken:
        AppSnack.error(
            context,
            l10n.symbolTaken);
      case SymbolOutcome.saved || SymbolOutcome.removed:
        if (outcome == SymbolOutcome.removed) _text.clear();
        ref
          ..invalidate(myWorkspacesProvider)
          ..invalidate(workspaceEmblemOfProvider(widget.workspaceId))
          ..invalidate(workspaceEmblemProvider);
        if (outcome == SymbolOutcome.saved) {
          AppSnack.success(context, l10n.symbolSaved);
        }
      case null:
        break;
    }
  }

  Future<void> _save() => _run(
        (s) => s.choose(
          workspaceId: widget.workspaceId,
          text: _text.text,
          colourHex: _colour,
        ),
      );

  Future<void> _remove() => _run((s) => s.remove(widget.workspaceId));

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final workspace = ref
        .watch(myWorkspacesProvider)
        .value
        ?.where((w) => w.id == widget.workspaceId)
        .firstOrNull;
    final stored = workspace == null ? null : WorkspaceSymbol.of(workspace.branding);
    if (!_seeded && stored != null) {
      _seeded = true;
      _text.text = stored.text;
      _colour = stored.colourHex;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.symbolTitle, style: theme.textTheme.titleSmall),
        Text(
          l10n.symbolHint,
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            if (workspace != null)
              // the letters and the colour as they are chosen, before they are saved
              ListenableBuilder(
                listenable: _text,
                builder: (context, _) => MeFace.business(
                  workspace.name,
                  hue: Color(parseHexColor(_colour)!),
                  letters: _text.text.trim().isEmpty ? null : _text.text.trim().toUpperCase(),
                  size: 48,
                ),
              ),
            const SizedBox(width: AppSpacing.md),
            SizedBox(
              width: 160,
              child: AppTextField(
                key: const ValueKey('symbol-letters'),
                controller: _text,
                maxLength: TextLimits.workspaceSymbol,
                textCapitalization: TextCapitalization.characters,
                label: l10n.symbolLetters,
                counter: false,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final hex in symbolColours)
              Semantics(
                button: true,
                selected: hex == _colour,
                label: hex,
                child: InkWell(
                  key: ValueKey('symbol-colour-$hex'),
                  borderRadius: BusinessIcon.cornersOf(KitMetrics.minTarget),
                  onTap: () => setState(() => _colour = hex),
                  // #3947 — a target of the kit's minimum size.
                  child: Container(
                    width: KitMetrics.minTarget,
                    height: KitMetrics.minTarget,
                    decoration: BoxDecoration(
                      borderRadius: BusinessIcon.cornersOf(KitMetrics.minTarget),
                      color: Color(parseHexColor(hex)!),
                      border: Border.all(
                        width: hex == _colour ? 3 : 1,
                        color: hex == _colour
                            ? theme.colorScheme.onSurface
                            : theme.colorScheme.outlineVariant,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            FilledButton.tonal(
              key: const ValueKey('symbol-save'),
              onPressed: _busy ? null : _save,
              child: Text(l10n.commonSave),
            ),
            TextButton(
              key: const ValueKey('symbol-remove'),
              onPressed: _busy || stored == null ? null : _remove,
              child: Text(l10n.emblemRemove),
            ),
          ],
        ),
      ],
    );
  }
}
