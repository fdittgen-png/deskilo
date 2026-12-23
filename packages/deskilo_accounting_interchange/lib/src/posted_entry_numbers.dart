// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the entries of a local book are named in a file: by the document they
// book, `-2`, `-3`... for further ones of the same document in the same journal.
// The parts of a credit note's refund and the payments of an invoice are counted
// as they were recorded, not by their days, so one recorded later never changes
// the name of an earlier one.
import 'dart:math';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// The name of each of [postings], in their order: [baseOf] it, the journal and
/// the document, then the count of the entries with that base. A further part of
/// a refund ([Posting.part]) counts behind every entry that is none, a further
/// payment of an invoice behind the first one. Two closed months can each hold a
/// first payment of the same invoice: beside further payments the later one
/// takes the lowest number that is free, so those keep theirs.
Map<Posting, String> postedEntryNumbers(Iterable<Posting> postings, String Function(Posting posting) baseOf) {
  final others = <String, int>{};
  final doubled = _doubledFirstPayments(postings, baseOf);
  for (final p in postings) {
    if (doubled.contains(p)) continue;
    if (p.kind != PostingKind.refund && p.part == 1) others.update(baseOf(p), (n) => n + 1, ifAbsent: () => 1);
  }
  final seen = <String, int>{};
  final names = Map<Posting, String>.identity();
  final used = <String>{};
  for (final p in postings) {
    if (doubled.contains(p)) continue;
    final base = baseOf(p);
    final before = others[base] ?? 0;
    final n = p.part > 1
        ? p.kind == PostingKind.refund
              ? before + p.part
              // The first payment is among those before. It is missing when it moved no money, or lies outside the file.
              : max(before + p.part - 1, p.part)
        : seen.update(base, (n) => n + 1, ifAbsent: () => 1);
    used.add(names[p] = n == 1 ? base : '$base-$n');
  }
  // They come last, when it is known which numbers the others have.
  for (final p in doubled) {
    final base = baseOf(p);
    var n = 2;
    while (!used.add('$base-$n')) {
      n++;
    }
    names[p] = '$base-$n';
  }
  return names;
}

/// The first payments among [postings] that stand behind another first payment
/// of the same base, where that base has further payments too. Without those the
/// plain count already gives each its own number.
Set<Posting> _doubledFirstPayments(Iterable<Posting> postings, String Function(Posting posting) baseOf) {
  final receipts = [
    for (final p in postings)
      if (p.kind == PostingKind.receipt) p,
  ];
  final further = {
    for (final p in receipts)
      if (p.part > 1) baseOf(p),
  };
  final begun = <String>{};
  return Set.identity()..addAll([
    for (final p in receipts)
      if (p.part == 1 && further.contains(baseOf(p)) && !begun.add(baseOf(p))) p,
  ]);
}
