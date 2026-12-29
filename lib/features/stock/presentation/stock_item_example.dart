// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The example in the form for goods: what buying and selling the item as it stands there will do to the stock and the money.
// It is asked for half a second after the last change. It never holds the form up: Save does not wait for it.
import 'dart:async';
import 'dart:convert' show jsonEncode;

import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_durations.dart';
import '../../../core/ui/form_kit.dart';
import '../domain/item_example.dart';
import 'stock_item_example_draft.dart';
import 'stock_item_example_text.dart';
import 'stock_item_form_draft.dart';

/// Works an example out from a draft; null on a server that cannot.
typedef ItemExampleAsk = Future<ItemExample?> Function(Map<String, Object?> draft);

/// The block with the example of one open form.
class StockItemExample extends StatefulWidget {
  const StockItemExample({super.key, required this.form, required this.ask});

  final StockItemFormDraft form;
  final ItemExampleAsk ask;

  /// How long nothing is typed before the example is worked out.
  static const pause = AppDurations.exampleDebounce;

  @override
  State<StockItemExample> createState() => _StockItemExampleState();
}

/// Asks for the example and keeps the last one while a newer one is on its way.
class _StockItemExampleState extends State<StockItemExample> {
  /// The draft the example is, or will be, for; null while there is none to ask for.
  String? _draft;
  ItemExample? _shown;
  bool _waiting = false;
  bool _failed = false;

  /// The server has no such function: it is not asked again while this form is open.
  bool _absent = false;
  Timer? _pause;

  /// The number of the last question; an answer to an earlier one is left aside.
  int _question = 0;
  Listenable? _fields;

  @override
  void initState() {
    super.initState();
    _listen();
    _look();
  }

  @override
  void didUpdateWidget(StockItemExample old) {
    super.didUpdateWidget(old);
    // rows may have come or gone since
    _listen();
    _look();
  }

  @override
  void dispose() {
    _pause?.cancel();
    _fields?.removeListener(_typed);
    super.dispose();
  }

  /// Listens to the text fields the form has now.
  void _listen() {
    _fields?.removeListener(_typed);
    _fields = Listenable.merge(itemExampleFields(widget.form))..addListener(_typed);
  }

  /// A key was pressed in one of the fields.
  void _typed() {
    if (mounted) setState(_look);
  }

  /// Compares the form with the draft asked for last, and starts the pause when it says something else.
  void _look() {
    if (_absent) return;
    final draft = itemExampleDraft(widget.form);
    final key = draft == null ? null : jsonEncode(draft);
    if (key == _draft) return;
    _draft = key;
    _question++;
    _pause?.cancel();
    _waiting = draft != null;
    if (draft == null) {
      _shown = null;
      _failed = false;
      return;
    }
    _pause = Timer(StockItemExample.pause, () => unawaited(_ask(draft)));
  }

  /// Asks for the example of [draft]; the answer counts only while no newer question was asked.
  Future<void> _ask(Map<String, Object?> draft) async {
    final question = ++_question;
    var failed = false;
    final answer = await guardRead<ItemExample?>(
      domain: 'stock',
      message: 'the example of an item was not worked out',
      read: () => widget.ask(draft),
      fallback: (_) {
        failed = true;
        return null;
      },
    );
    if (!mounted || question != _question) return;
    setState(() {
      _waiting = false;
      _failed = failed;
      _absent = !failed && answer == null;
      if (!failed) _shown = answer;
    });
  }

  /// Asks again for the draft that stands there.
  void _again() {
    final draft = itemExampleDraft(widget.form);
    if (draft == null) return;
    setState(() => _waiting = true);
    unawaited(_ask(draft));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final shown = _shown;
    final said = shown == null ? const <ItemExampleSaid>[] : itemExampleWords(context, widget.form, shown);
    if (_absent || (!_failed && said.isEmpty)) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.lg),
      child: Column(
        key: const ValueKey('stock-item-example'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(child: Text(l10n.stockItemExampleTitle, style: theme.textTheme.titleSmall)),
              // its room is kept, so that nothing moves while an example is worked out
              Visibility.maintain(
                visible: _waiting,
                child: Icon(Icons.hourglass_empty, key: const ValueKey('stock-item-example-waiting'), size: 18, semanticLabel: l10n.stockItemExampleWaiting),
              ),
            ],
          ),
          const FormGap.small(),
          if (_failed) ...[
            Text(l10n.stockItemExampleFailed, key: const ValueKey('stock-item-example-failed'), style: theme.textTheme.bodySmall),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(key: const ValueKey('stock-item-example-again'), onPressed: _waiting ? null : _again, child: Text(l10n.commonRetry)),
            ),
          ],
          // one region: a screen reader says it once when the example changed, not at every key
          if (said.isNotEmpty)
            Semantics(
              container: true,
              liveRegion: true,
              child: Opacity(
                opacity: _waiting || _failed ? 0.6 : 1,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (i, s) in said.indexed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                        child: Text(
                          s.text,
                          key: ValueKey('stock-item-example-$i'),
                          style: s.hint ? theme.textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic) : theme.textTheme.bodyMedium,
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
