// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether the fingerprints of a list's invoices still match their documents.
// What is true of all of them is said once, above the list ("Integrity
// verified: all 14 invoices"); only an invoice that is not verified says so
// on its own row ([invoiceIntegrityMark]).
//
// The server checks one invoice at a time, so the newest are checked when the
// list opens and the rest when a person asks; the line says how many of how
// many. Each is asked about once while the list is open, and one the server
// gave no answer for counts as not checked.
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/kit/status_chip.dart';
import '../../../../l10n/app_localizations.dart';
import '../../providers/money_providers.dart';

/// What the check of a fingerprint answers; the name is the server's word, and any other word reads as [unverifiable].
enum InvoiceIntegrity {
  verified,
  altered,

  /// Signed before the formula was kept with the document, whose columns later changes of the database rewrote: nobody
  /// altered it, and it cannot be proved.
  unverifiable,
}

/// The mark of an invoice whose fingerprint is not verified.
StatusChip invoiceIntegrityMark(AppLocalizations l10n, String invoiceId, InvoiceIntegrity integrity) => StatusChip(
  key: ValueKey('invoice-integrity-$invoiceId'),
  label: switch (integrity) {
    InvoiceIntegrity.verified => l10n.invoiceIntegrityVerified,
    InvoiceIntegrity.altered => l10n.invoiceIntegrityAltered,
    InvoiceIntegrity.unverifiable => l10n.invoiceIntegrityUnverifiable,
  },
  tone: integrity == InvoiceIntegrity.altered ? StatusTone.due : StatusTone.neutral,
);

/// Draws a list of [invoiceIds] with its one [line] above it and the exceptions by id.
typedef InvoiceIntegrityBuilder = Widget Function(
  BuildContext context,
  Widget line,
  Map<String, InvoiceIntegrity> exceptions,
);

/// Checks the invoices of a list and hands [builder] what to say of them.
class InvoiceIntegrityCheck extends ConsumerStatefulWidget {
  const InvoiceIntegrityCheck({super.key, required this.invoiceIds, required this.builder});

  /// The invoices of the list, the newest first.
  final List<String> invoiceIds;
  final InvoiceIntegrityBuilder builder;

  /// How many are checked when the list opens.
  @visibleForTesting
  static const int atFirst = 50;

  @override
  ConsumerState<InvoiceIntegrityCheck> createState() => _InvoiceIntegrityCheckState();
}

class _InvoiceIntegrityCheckState extends ConsumerState<InvoiceIntegrityCheck> {
  /// How many the server is asked about at the same time.
  static const int _atOnce = 10;

  final _answers = <String, InvoiceIntegrity>{};

  /// Asked about, and not answered yet.
  final _asked = <String>{};

  @override
  void initState() {
    super.initState();
    _checkFirst();
  }

  @override
  void didUpdateWidget(InvoiceIntegrityCheck old) {
    super.didUpdateWidget(old);
    if (!listEquals(old.invoiceIds, widget.invoiceIds)) _checkFirst();
  }

  void _checkFirst() => _check(widget.invoiceIds.take(InvoiceIntegrityCheck.atFirst)).ignore();

  Future<void> _check(Iterable<String> ids) async {
    final open = [
      for (final id in ids)
        if (!_answers.containsKey(id) && _asked.add(id)) id,
    ];
    for (var from = 0; from < open.length; from += _atOnce) {
      final some = open.sublist(from, math.min(from + _atOnce, open.length));
      final answers = await Future.wait(some.map(_answerOf));
      if (!mounted) return;
      setState(() {
        _asked.removeAll(some);
        for (final (i, id) in some.indexed) {
          if (answers[i] case final answer?) _answers[id] = answer;
        }
      });
    }
  }

  /// The server's answer for [id], null when it gave none.
  Future<InvoiceIntegrity?> _answerOf(String id) => guardRead(
    domain: 'money',
    message: 'the integrity of an invoice was not checked',
    read: () async =>
        InvoiceIntegrity.values.asNameMap()[await ref.read(documentNumberingProvider).verifyInvoiceSignature(id)] ??
        InvoiceIntegrity.unverifiable,
    fallback: (_) => null,
  );

  @override
  Widget build(BuildContext context) {
    final ids = widget.invoiceIds;
    final known = [for (final id in ids) ?_answers[id]];
    final allBefore = ids.isNotEmpty && known.length == ids.length && known.every((k) => k == InvoiceIntegrity.unverifiable);
    return widget.builder(
      context,
      _line(context, known, allBefore: allBefore),
      {
        // true of every invoice, it stands in the line
        if (!allBefore)
          for (final id in ids)
            if (_answers[id] case final answer? when answer != InvoiceIntegrity.verified) id: answer,
      },
    );
  }

  Widget _line(BuildContext context, List<InvoiceIntegrity> known, {required bool allBefore}) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final ids = widget.invoiceIds;
    final verified = known.where((k) => k == InvoiceIntegrity.verified).length;
    final waiting = ids.any(_asked.contains);
    final words = switch (known.length) {
      0 when waiting => l10n.invoiceIntegrityChecking,
      _ when allBefore => l10n.invoiceIntegrityAllBefore(ids.length),
      _ when verified == ids.length => l10n.invoiceIntegrityAllVerified(ids.length),
      _ => l10n.invoiceIntegrityOfAll(verified, ids.length),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: Wrap(
        spacing: AppSpacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            words,
            key: const ValueKey('invoice-integrity-all'),
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          if (!waiting && known.length < ids.length)
            TextButton(
              key: const ValueKey('invoice-integrity-check-rest'),
              onPressed: () => setState(() => _check(ids).ignore()),
              child: Text(l10n.invoiceIntegrityCheckRest),
            ),
        ],
      ),
    );
  }
}
