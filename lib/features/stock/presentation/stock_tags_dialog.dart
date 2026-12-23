// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4363 (G14) -- the tags of one item or one place: the active ones, "Read a tag" (the phone's NFC) to bind one,
// and a way to retire one with a reason. Binding keeps ONE request id per tag read, so a retry after a lost
// answer, or the same chip read again, answers once and never binds a second tag. A refusal is said in words and
// changes nothing. It shows only where the business uses tags and the person may manage the stock.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/kit/choice_menu.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/stock_config.dart';
import '../domain/stock_tags.dart';
import '../providers/stock_providers.dart';
import 'stock_config_text.dart';
import 'stock_nfc_button.dart';

/// Opens the tags of [owner]; [name] is what the title names.
Future<void> showStockTagsDialog(BuildContext context, {required String workspaceId, required TagOwner owner, required String name}) =>
    showAppDialog<void>(
      context: context,
      builder: (_) => _TagsDialog(workspaceId: workspaceId, owner: owner, name: name),
    );

class _TagsDialog extends ConsumerStatefulWidget {
  const _TagsDialog({required this.workspaceId, required this.owner, required this.name});

  final String workspaceId;
  final TagOwner owner;
  final String name;

  @override
  ConsumerState<_TagsDialog> createState() => _TagsDialogState();
}

class _TagsDialogState extends ConsumerState<_TagsDialog> {
  late Future<List<StockTag>> _tags = _read();

  /// One request id per chip read in this dialog: the same chip again is the same request.
  final Map<String, String> _requests = {};
  String? _problem;

  /// What the last command did, said here and not in a snack (the dialog is where the eyes are).
  String? _status;

  Future<List<StockTag>> _read() => ref.read(stockTagsStoreProvider).tags(widget.workspaceId, widget.owner);

  void _reload() => setState(() => _tags = _read());

  Future<void> _bind(String uid) async {
    final l10n = context.l10n;
    final code = uid.toUpperCase();
    final problem = await guardSave(
      domain: 'stock',
      message: 'a tag was not bound',
      requestId: _requests.putIfAbsent(code, newRequestId),
      action: () async {
        final answer = await ref.read(stockTagsStoreProvider).bind(
          widget.workspaceId,
          requestId: _requests.putIfAbsent(code, newRequestId),
          code: code,
          owner: widget.owner,
        );
        // answered: the next read of the same chip is a new request (and says "already bound here")
        _requests.remove(code);
        if (!mounted) return;
        setState(() {
          _problem = null;
          _status = answer.replayed ? l10n.stockTagsAlready(answer.tag.code) : l10n.stockTagsBound(answer.tag.code);
        });
        _reload();
      },
      problem: (e) {
        // a refusal is an answer: a new attempt is a new request; an unknown outcome (the connection) keeps its
        // request id, so the retry answers once
        if (e is StockConfigFailure) _requests.remove(code);
        return stockProblemText(l10n, e, subject: StockSubject.tag);
      },
    );
    if (problem != null && mounted) setState(() => _problem = problem);
  }

  Future<void> _retire(StockTag tag, String reason) async {
    final l10n = context.l10n;
    final problem = await guardSave(
      domain: 'stock',
      message: 'a tag was not retired',
      action: () async {
        await ref.read(stockTagsStoreProvider).retire(widget.workspaceId, requestId: newRequestId(), code: tag.code, reason: reason);
        if (!mounted) return;
        setState(() {
          _problem = null;
          _status = l10n.stockTagsRetired(tag.code);
        });
        _reload();
      },
      problem: (e) => stockProblemText(l10n, e, subject: StockSubject.tag),
    );
    if (problem != null && mounted) setState(() => _problem = problem);
  }

  String _reasonLabel(AppLocalizations l10n, String reason) => switch (StockTagRetireReason.of(reason)) {
    StockTagRetireReason.lost => l10n.stockTagReasonLost,
    StockTagRetireReason.damaged => l10n.stockTagReasonDamaged,
    StockTagRetireReason.replaced || StockTagRetireReason.unknown => l10n.stockTagReasonReplaced,
  };

  /// One tag as a row; [title] names a piece (the code then sits under it), else the code is the title.
  Widget _tagTile(AppLocalizations l10n, StockTag t, {String? title}) => ListTile(
        key: ValueKey('${title == null ? 'stock-tag' : 'stock-piece'}-${t.code}'),
        contentPadding: EdgeInsets.zero,
        leading: Icon(t.isUhf ? Icons.sensors : Icons.nfc),
        title: Text(title ?? t.code),
        subtitle: Text(title == null ? (t.isUhf ? l10n.stockTagKindUhf : l10n.stockTagKindNfc) : '${t.code} · ${t.isUhf ? l10n.stockTagKindUhf : l10n.stockTagKindNfc}'),
        trailing: ChoiceMenuButton<String>(
          key: ValueKey('stock-tag-retire-${t.code}'),
          tooltip: l10n.stockTagsRetireWhy,
          icon: const Icon(Icons.link_off),
          onSelected: (reason) => _retire(t, reason),
          choices: () => [
            for (final reason in stockTagRetireReasons)
              MenuChoice(key: ValueKey('stock-tag-retire-${t.code}-$reason'), value: reason, label: _reasonLabel(l10n, reason)),
          ],
        ),
    );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      key: const ValueKey('stock-tags-dialog'),
      title: Row(
        children: [
          Expanded(child: Text(l10n.stockTagsTitle(widget.name))),
          HelpDot(l10n.stockTagsOpen, anchor: MoneyHelpAnchor.moneyStockNfc),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: FutureBuilder<List<StockTag>>(
          future: _tags,
          builder: (context, snapshot) {
            if (snapshot.hasError) return Text(l10n.stockTagsFailed, key: const ValueKey('stock-tags-failed'));
            final tags = snapshot.data;
            return SingleChildScrollView(
              child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (tags != null && tags.isEmpty) Text(l10n.stockTagsNone, key: const ValueKey('stock-tags-none')),
                if (tags != null && tags.isNotEmpty && tags.every((t) => t.isUhf))
                  Text(l10n.stockTagsUhfOnly, key: const ValueKey('stock-tags-uhf-only')),
                for (final t in (tags ?? const <StockTag>[]).where((t) => !t.isPiece)) _tagTile(l10n, t),
                if (tags != null && tags.any((t) => t.isPiece)) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    l10n.stockTagsPieces(tags.where((t) => t.isPiece).length),
                    key: const ValueKey('stock-tags-pieces'),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  for (final (i, t) in tags.where((t) => t.isPiece).indexed) _tagTile(l10n, t, title: l10n.stockTagPiece('${i + 1}')),
                ],
                const SizedBox(height: AppSpacing.sm),
                StockNfcButton(onUid: _bind),
                if (_status != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(_status!, key: const ValueKey('stock-tags-status')),
                ],
                if (_problem != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(_problem!, key: const ValueKey('stock-tags-problem'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ],
              ],
            ),
            );
          },
        ),
      ),
      actions: [TextButton(key: const ValueKey('stock-tags-close'), onPressed: () => Navigator.of(context).pop(), child: Text(l10n.stockTagsClose))],
    );
  }
}
