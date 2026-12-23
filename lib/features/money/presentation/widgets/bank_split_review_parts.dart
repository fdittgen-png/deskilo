// SPDX-License-Identifier: AGPL-3.0-or-later
part of 'bank_split_review.dart';

/// What the review draws, step by step.
extension _ReviewPages on _BankSplitReviewState {
  String _amount(int cents) => appFormatOf(context).moneyIn(_line.currency).formatMinor(cents);

  /// The day the customer said they paid, and how many invoices that settled.
  String _declaredDetail(DeclaredPayment p) {
    final day = appFormatOf(context).dates(DateShape.date);
    return context.l10n.bankMatchDeclaredLine(p.paidOn == null ? '' : day.format(p.paidOn!), p.invoiceNumbers.length);
  }

  Widget _cancelButton() => TextButton(
    key: const ValueKey('bank-match-cancel'),
    onPressed: () => Navigator.of(context).maybePop(),
    child: Text(context.l10n.commonCancel),
  );

  /// The invoices to choose from; as a further step those that can join the plan.
  Widget _buildList(BuildContext context) {
    final l10n = context.l10n;
    final adds = _step == _Step.add;
    return TaskChoice(
      key: ValueKey(_step),
      title: adds ? l10n.bankReviewAdd : l10n.bankMatchTitle(_amount(_plan.freeCents)),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BankMovementFacts(line: _line),
          const FormGap.small(),
          // A payment the customer declared goes before any invoice.
          if (!adds && _customer == null && _line.declaredCandidates.isNotEmpty) ...[
            Text(l10n.bankMatchDeclaredHeading, key: const ValueKey('bank-match-declared-heading'), style: Theme.of(context).textTheme.titleSmall),
            for (final p in _line.declaredCandidates)
              ListTile(
                key: ValueKey('bank-match-declared-${p.id}'),
                title: Text('${p.payer} · ${_amount(p.amountCents)}'),
                subtitle: Text(_declaredDetail(p)),
                onTap: () {
                  _declared = p;
                  _go(_Step.review);
                },
              ),
          ],
          if (!adds) Text(l10n.bankMatchPick, style: Theme.of(context).textTheme.bodySmall),
          BankInvoiceSearch(
            line: _line,
            plan: _plan,
            open: [
              for (final i in bankInvoicesFor(_item, _open))
                if (_customer == null || i.memberId == _customer) i,
            ],
            onChosen: _choose,
          ),
          if (!adds) _otherEnds(),
        ],
      ),
      actions: [
        if (adds)
          TextButton(key: const ValueKey('bank-review-back'), onPressed: () => _go(_Step.review), child: Text(l10n.bankReviewBack))
        else
          _cancelButton(),
      ],
    );
  }

  /// The customers with an open invoice this movement could pay; each opens the list of its own.
  Widget _buildCustomers(BuildContext context) => TaskChoice(
    key: ValueKey(_step),
    title: context.l10n.bankReviewChangeCustomer,
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final g in addableInvoices(_plan, _open))
          ListTile(
            key: ValueKey('bank-review-customer-${g.customerId}'),
            title: Text(g.customerName),
            subtitle: Text(g.invoices.map((i) => i.number).join(', '), maxLines: 1, overflow: TextOverflow.ellipsis),
            onTap: () {
              _customer = g.customerId;
              _go(_Step.list);
            },
          ),
      ],
    ),
    actions: [_cancelButton()],
  );

  /// The ends of money in that settle no invoice.
  Widget _otherEnds() {
    if (!widget.offerOthers) return const SizedBox.shrink();
    final l10n = context.l10n;
    Widget end(String key, String label, BankOtherEnd other) => OutlinedButton(
      key: ValueKey(key),
      onPressed: _sending != _Sending.no
          ? null
          : () => Navigator.of(context).pop<BankReviewNext>((other: other, declared: null)),
      child: Text(label),
    );
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Wrap(
        spacing: AppSpacing.sm,
        children: [
          end('bank-match-as-payment', l10n.bankMatchAsPayment, BankOtherEnd.payment),
          if (_line.payoutCandidates.isNotEmpty) end('bank-match-as-payout', l10n.bankMatchAsPayout, BankOtherEnd.payout),
          end('bank-match-set-aside', l10n.bankSetAsideAction, BankOtherEnd.setAside),
        ],
      ),
    );
  }

  Widget _buildReview(BuildContext context) {
    final l10n = context.l10n;
    final idle = _sending == _Sending.no;
    final declared = _declared;
    return TaskChoice(
      key: ValueKey(_step),
      title: l10n.bankSplitReviewTitle,
      content: Focus(
        focusNode: _focus,
        child: Column(
          key: const ValueKey('bank-review'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BankMovementFacts(line: _line),
            const FormGap.small(),
            if (declared != null) ...[
              Text(l10n.bankMatchDeclaredHeading, style: Theme.of(context).textTheme.titleSmall),
              Text('${declared.payer} · ${_amount(declared.amountCents)}', key: ValueKey('bank-review-declared-${declared.id}')),
              Text(_declaredDetail(declared)),
            ],
            for (final p in _plan.parts) _part(p, enabled: idle),
            if (declared == null) ...[
              Text(
                l10n.bankReviewTotals(_amount(_plan.appliedCents), _amount(math.max(0, _plan.unallocatedCents))),
                key: const ValueKey('bank-review-totals'),
                style: Theme.of(context).textTheme.titleSmall,
              ),
              if (_plan.parts.length == 1 && _plan.parts.single.stillDueCents > 0)
                Text(l10n.bankReviewRestOpen(_amount(_plan.parts.single.stillDueCents)), key: const ValueKey('bank-review-rest-open')),
              if (_plan.unallocatedCents > 0) _credit(enabled: idle),
            ],
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                if (declared == null && addableInvoices(_plan, _open).isNotEmpty)
                  TextButton(key: const ValueKey('bank-review-add'), onPressed: idle ? () => _go(_Step.add) : null, child: Text(l10n.bankReviewAdd)),
                TextButton(key: const ValueKey('bank-review-change-invoice'), onPressed: idle ? _changeInvoice : null, child: Text(l10n.bankReviewChangeInvoice)),
                TextButton(key: const ValueKey('bank-review-change-customer'), onPressed: idle ? _changeCustomer : null, child: Text(l10n.bankReviewChangeCustomer)),
              ],
            ),
            _otherEnds(),
            if (_sending == _Sending.unanswered) Text(l10n.bankReviewNoAnswer, key: const ValueKey('bank-review-silent')),
            if (_problem case final problem?)
              Semantics(
                liveRegion: true,
                child: Text(problem, key: const ValueKey('bank-review-problem'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
          ],
        ),
      ),
      actions: [_cancelButton(), _mainButton()],
    );
  }

  /// One invoice of the plan: whose it is, its equation, its amount, and its removal while others stand.
  Widget _part(BankPlanPart p, {required bool enabled}) {
    final l10n = context.l10n;
    final last = _plan.parts.any((o) => o.invoiceId == _edited) ? _edited : _plan.parts.last.invoiceId;
    return Column(
      key: ValueKey('bank-review-part-${p.invoiceId}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('${p.customerName} · ${p.number}', style: Theme.of(context).textTheme.titleSmall),
        Text(l10n.bankReviewEquation(_amount(p.openCents), _amount(p.appliedCents), _amount(math.max(0, p.stillDueCents)))),
        const FormGap.small(),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AppTextField(
                key: ValueKey('bank-review-amount-${p.invoiceId}'),
                controller: _amounts.putIfAbsent(p.invoiceId, () => TextEditingController(text: centsToMajor(p.appliedCents))),
                label: l10n.bankReviewAmount(p.number),
                enabled: enabled,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                error: switch (p.error) {
                  BankPartError.notPositive => l10n.bankReviewAmountMissing,
                  BankPartError.aboveDue => l10n.bankReviewAmountAboveDue,
                  null => _plan.exceedsFree && p.invoiceId == last ? l10n.bankReviewAmountAboveFree : null,
                },
                onChanged: (text) => _update(() {
                  TaskSession.maybeOf(context)?.markChanged();
                  _edited = p.invoiceId;
                  _plan = _plan.withAmount(p.invoiceId, appFormatOf(context).parseMinor(text) ?? 0);
                }),
              ),
            ),
            if (_plan.parts.length > 1)
              IconButton(
                key: ValueKey('bank-review-remove-${p.invoiceId}'),
                tooltip: l10n.bankReviewRemove(p.number),
                icon: const Icon(Icons.close),
                onPressed: enabled ? () => _update(() {
                  _plan = _plan.remove(p.invoiceId);
                  _forgetAmounts();
                }) : null,
              ),
          ],
        ),
        const FormGap.small(),
      ],
    );
  }

  /// What becomes of the money no invoice takes: credit of the customer, seen and ticked; one invoice paid whole also
  /// offers to give it back or to force the match.
  Widget _credit({required bool enabled}) {
    final l10n = context.l10n;
    final credit = Text(l10n.bankReviewRestCredit(_amount(_plan.unallocatedCents)));
    if (!_mayResolve) {
      return CheckboxListTile(
        key: const ValueKey('bank-review-keep-credit'),
        contentPadding: EdgeInsets.zero,
        value: _keepsCredit,
        onChanged: enabled ? (v) => _update(() => _keepsCredit = v ?? false) : null,
        title: credit,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.invoiceMatchOver(_amount(_plan.unallocatedCents))),
        RadioGroup<_Rest>(
          key: const ValueKey('bank-match-over-group'),
          groupValue: _rest,
          onChanged: (v) => _update(() => _rest = enabled ? v ?? _rest : _rest),
          child: Column(
            children: [
              RadioRow<_Rest>(key: const ValueKey('bank-match-keep-credit'), value: _Rest.credit, title: credit),
              RadioRow<_Rest>(key: const ValueKey('bank-match-credit-note'), value: _Rest.creditNote, title: Text(l10n.invoiceMatchCreditNote)),
              RadioRow<_Rest>(key: const ValueKey('bank-match-force'), value: _Rest.forced, title: Text(l10n.invoiceMatchForce)),
            ],
          ),
        ),
        if (_rest == _Rest.forced)
          AppTextField(key: const ValueKey('bank-match-note'), controller: _note, label: l10n.invoiceMatchNoteLabel, error: _noteError, maxLines: 2),
      ],
    );
  }

  /// The one next act: confirm by its name, wait, check, try again, or review again.
  Widget _mainButton() {
    final l10n = context.l10n;
    final (String label, VoidCallback? act) = switch (_sending) {
      _Sending.unanswered => (l10n.bankReviewCheck, _check),
      _Sending.yes => (_confirmLabel(), null),
      _Sending.no when _declared != null => (
        l10n.bankMatchConfirm,
        () => Navigator.of(context).pop<BankReviewNext>((other: null, declared: _declared)),
      ),
      _Sending.no when _stale => (l10n.bankReviewAgain, _again),
      _Sending.no => (_problem == null ? _confirmLabel() : l10n.commonRetry, _ready ? _send : null),
    };
    return FilledButton(
      key: const ValueKey('bank-match-confirm'),
      onPressed: act,
      child: _sending == _Sending.yes
          ? Semantics(label: label, child: const SizedBox.square(dimension: AppSpacing.lg, child: CircularProgressIndicator(strokeWidth: 2)))
          : Text(label),
    );
  }

  String _confirmLabel() {
    final applied = _amount(_plan.appliedCents);
    return _plan.parts.length == 1 && _plan.parts.single.stillDueCents > 0
        ? context.l10n.bankReviewConfirmPartial(applied)
        : context.l10n.bankReviewConfirm(_plan.parts.length, applied);
  }

  /// What the page says once the plan is booked: the invoices, what they still owe, and what stays credit.
  String _settledText() {
    final l10n = context.l10n;
    final numbers = _plan.parts.map((p) => p.number).join(', ');
    final due = _plan.parts.fold(0, (sum, p) => sum + p.stillDueCents);
    return [
      if (due > 0) l10n.bankReviewPays(numbers, _amount(due)) else l10n.bankReviewSettles(numbers),
      if (_plan.unallocatedCents > 0 && !_resolves) l10n.bankReviewCreditLeft(_amount(_plan.unallocatedCents)),
    ].join(', ');
  }
}
