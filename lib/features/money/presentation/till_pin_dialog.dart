// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Someone else approves at the till: the cashier picks who, and that person types their PIN. One dialog for a discount
// above the limit, a refund and a cash difference; what is approved, and what a refusal says, comes from the caller.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/form_scroll.dart';
import '../../../core/ui/open_modal.dart';
import '../domain/till_discount_approval.dart';

/// The words and the calls of one approval; [name] starts the key of each of its fields.
class TillPinAsk {
  const TillPinAsk({
    required this.name,
    required this.title,
    required this.who,
    required this.nobody,
    required this.approvers,
    required this.approve,
    this.why,
  });

  final String name;
  final String title;

  /// What stands above the people to choose from.
  final String who;

  /// Said when nobody may approve.
  final String nobody;

  /// Why someone is asked; null when the title says enough.
  final String? why;

  /// Whom the till may ask.
  final Future<List<TillApprover>> Function() approvers;

  /// The answer of the person with their PIN: null once approved, else the words of the refusal.
  final Future<String?> Function(TillApprover who, String pin) approve;
}

/// Opens the dialog for [ask]; true once approved, false when it was cancelled.
Future<bool> showTillPinDialog(BuildContext context, TillPinAsk ask) async =>
    await showAppDialog<bool>(context: context, builder: (_) => _TillPinDialog(ask: ask)) ?? false;

class _TillPinDialog extends StatefulWidget {
  const _TillPinDialog({required this.ask});

  final TillPinAsk ask;

  @override
  State<_TillPinDialog> createState() => _TillPinDialogState();
}

class _TillPinDialogState extends State<_TillPinDialog> {
  late Future<List<TillApprover>> _whom = widget.ask.approvers();
  final TextEditingController _pin = TextEditingController();
  TillApprover? _picked;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  /// Sends the PIN; a refusal empties the field and says why.
  Future<void> _approve() async {
    final who = _picked;
    if (who == null || _pin.text.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final refused = await widget.ask.approve(who, _pin.text);
    if (!mounted) return;
    if (refused == null) {
      Navigator.of(context).pop(true);
      return;
    }
    _pin.clear();
    setState(() {
      _busy = false;
      _error = refused;
    });
  }

  /// The people to choose from and the PIN.
  Widget _form(BuildContext context, List<TillApprover> whom) {
    final ask = widget.ask;
    return FormScroll(
      children: [
        if (ask.why case final why?) ...[Text(why, key: ValueKey('${ask.name}-why')), const FormGap()],
        Text(ask.who),
        const FormGap.small(),
        Wrap(
          key: ValueKey('${ask.name}-approvers'),
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final a in whom)
              ChoiceChip(
                key: ValueKey('${ask.name}-approver-${a.memberId}'),
                label: Text(a.name),
                selected: _picked?.memberId == a.memberId,
                onSelected: (_) => setState(() => _picked = a),
              ),
          ],
        ),
        const FormGap(),
        AppTextField(
          key: ValueKey('${ask.name}-pin'),
          controller: _pin,
          label: context.l10n.tillDiscountApprovePin,
          obscureText: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onSubmitted: (_) => _approve(),
        ),
        if (_error case final e?) ...[
          const FormGap.small(),
          Text(e, key: ValueKey('${ask.name}-error'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ask = widget.ask;
    return AlertDialog(
      key: ValueKey('${ask.name}-approval'),
      title: Text(ask.title),
      content: FutureBuilder<List<TillApprover>>(
        future: _whom,
        builder: (context, snap) {
          if (snap.hasError) {
            return ReadFailureBanner(error: snap.error!, onRetry: () => setState(() => _whom = ask.approvers()));
          }
          final whom = snap.data;
          if (whom == null) return const LinearProgressIndicator();
          if (whom.isEmpty) return Text(ask.nobody, key: ValueKey('${ask.name}-nobody'));
          return _form(context, whom);
        },
      ),
      actions: [
        TextButton(
          key: ValueKey('${ask.name}-cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          key: ValueKey('${ask.name}-approve'),
          onPressed: _busy ? null : _approve,
          child: Text(context.l10n.tillDiscountApproveConfirm),
        ),
      ],
    );
  }
}
