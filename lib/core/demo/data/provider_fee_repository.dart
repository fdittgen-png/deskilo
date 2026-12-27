// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../codes/dk_code.dart';
import '../../failure/app_failure.dart';
import '../routing/demo_routing_features.dart'
    show PaymentProvider, ProviderFeeChoice, ProviderFeeKind, ProviderFeeRepository, ProviderFeeSetup, ProviderFees;
import 'book_period_repository.dart';

/// How the fees of the providers are taxed, in memory, with the server's rules: a choice never reaches a closed period, the
/// latest choice for a day counts, and one request is kept once. The Demo's payments carry no fee, so a provider stands here
/// because the business takes payments with it.
class FakeProviderFeeRepository implements ProviderFeeRepository {
  FakeProviderFeeRepository({required this.today, this.connected = _none, this.periods});

  /// The business's day.
  final DateTime today;

  /// The providers the business takes payments with.
  final List<PaymentProvider> Function() connected;

  /// The closed periods and the files handed out; null for a business without any.
  final FakeBookPeriodRepository? periods;

  final Map<String, List<ProviderFeeChoice>> _choices = {};
  final Set<String> _requests = {};

  static List<PaymentProvider> _none() => const [];

  /// The last day of the latest closed period; null without one.
  DateTime? get _closedTo => _latest([for (final p in periods?.periods ?? const <BookPeriod>[]) if (p.closed) p.to]);

  static DateTime? _latest(Iterable<DateTime> days) =>
      days.fold(null, (last, d) => last == null || d.isAfter(last) ? d : last);

  /// The day after what was closed or handed out, else today: the Demo has no fee a choice could reach back to.
  DateTime get _firstOpenDay {
    final kept = _latest([
      ?_closedTo,
      for (final e in periods?.exports ?? const <BookExport>[])
        if (e.to.isBefore(today)) e.to,
    ]);
    return kept == null ? DateTime(today.year, today.month, today.day) : DateTime(kept.year, kept.month, kept.day + 1);
  }

  @override
  Future<ProviderFeeSetup> fetch(String workspaceId) async {
    final wires = {for (final p in connected()) p.wireName, ..._choices.keys}.toList()..sort();
    return ProviderFeeSetup(
      firstOpenDay: _firstOpenDay,
      providers: [for (final w in wires) ProviderFees(wire: w, choices: [...?_choices[w]])],
    );
  }

  @override
  Future<void> choose(
    String workspaceId, {
    required PaymentProvider provider,
    required ProviderFeeKind kind,
    required DateTime from,
    required String requestId,
  }) async {
    if (_requests.contains(requestId)) return;
    final day = DateTime(from.year, from.month, from.day);
    final closed = _closedTo;
    if (closed != null && !day.isAfter(closed)) {
      throw Refusal(
        code: DkCode.dkb08,
        message: 'the choice reaches a closed period of the books',
        details: jsonEncode({'day': isoDay(closed), 'what': 'fee_kind'}),
      );
    }
    _requests.add(requestId);
    _choices[provider.wireName] = [
      (kind: kind, from: day),
      for (final c in _choices[provider.wireName] ?? const <ProviderFeeChoice>[])
        if (c.from != day) c,
    ]..sort((a, b) => b.from.compareTo(a.from));
  }
}
