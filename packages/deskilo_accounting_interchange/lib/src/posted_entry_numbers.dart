// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the entries of a local book are named in a file: by the document they
// book, `-2`, `-3`... for further ones of the same document in the same journal.
// The parts of a credit note's refund and the payments of an invoice are counted
// as they were recorded, not by their days, so one recorded later never changes
// the name of an earlier one. The releases of the tax of a document are counted
// by the payment they follow.
import 'dart:math';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// The name of each of [postings], in their order: [baseOf] it, the journal and
/// the document, then the count of the entries with that base. A further part of
/// a refund ([Posting.part]) counts behind every entry that is none, a further
/// payment of an invoice behind the first one. Two closed months can each hold a
/// first payment of the same invoice: beside further payments the later one
/// takes the lowest number that is free, so those keep theirs. A release of tax
/// has the number of its payment; what else the journal books
/// for the document keeps its place in the order.
Map<Posting, String> postedEntryNumbers(Iterable<Posting> postings, String Function(Posting posting) baseOf) {
  final others = <String, int>{};
  final doubled = _doubledFirstPayments(postings, baseOf);
  final released = _releases(postings, baseOf);
  for (final p in postings) {
    if (doubled.contains(p) || released.containsKey(baseOf(p))) continue;
    if (p.kind != PostingKind.refund && p.part == 1) others.update(baseOf(p), (n) => n + 1, ifAbsent: () => 1);
  }
  final seen = <String, int>{};
  final names = Map<Posting, String>.identity();
  final used = <String>{};
  for (final r in released.entries) {
    names.addAll(_releaseNames(r.key, r.value));
  }
  used.addAll(names.values);
  for (final p in postings) {
    if (doubled.contains(p) || names.containsKey(p)) continue;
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

/// The entries of [postings] by base, in their order, for the bases that hold a
/// further release of tax ([Posting.part] above 1). Every other base is named by
/// the plain count.
Map<String, List<Posting>> _releases(Iterable<Posting> postings, String Function(Posting posting) baseOf) {
  final further = {
    for (final p in postings)
      if (p.kind == PostingKind.vatRelease && p.part > 1) baseOf(p),
  };
  final out = <String, List<Posting>>{};
  if (further.isEmpty) return out;
  for (final p in postings) {
    if (further.contains(baseOf(p))) out.putIfAbsent(baseOf(p), () => []).add(p);
  }
  return out;
}

/// The names of [entries], all of the same [base]. A release takes its own number,
/// one further for each entry of another kind that stands before it; those keep
/// the place they have. A number that is taken goes to the next free one.
Map<Posting, String> _releaseNames(String base, List<Posting> entries) {
  final names = Map<Posting, String>.identity();
  final used = <int>{};
  void name(Posting p, int wanted) {
    var n = wanted;
    while (!used.add(n)) {
      n++;
    }
    names[p] = n == 1 ? base : '$base-$n';
  }

  final numbers = _releaseNumbers(entries);
  // By number, so that a later payment never pushes an earlier one.
  final releases = numbers.keys.toList()..sort((a, b) => numbers[a]!.compareTo(numbers[b]!));
  for (final p in releases) {
    final others = entries.takeWhile((e) => !identical(e, p)).where((e) => e.kind != PostingKind.vatRelease).length;
    name(p, numbers[p]! + others);
  }
  for (final (n, p) in entries.indexed) {
    if (p.kind != PostingKind.vatRelease) name(p, n + 1);
  }
  return names;
}

/// The number of each release among [entries]: the payments before its own times
/// the rate groups one payment releases, and its place in its own day.
Map<Posting, int> _releaseNumbers(List<Posting> entries) {
  final places = Map<Posting, int>.identity();
  final seen = <(int, DateTime), int>{};
  for (final p in entries) {
    if (p.kind != PostingKind.vatRelease) continue;
    places[p] = seen.update((p.part, p.date), (n) => n + 1, ifAbsent: () => 1);
  }
  final groups = seen.values.fold(1, max);
  final out = Map<Posting, int>.identity();
  places.forEach((p, place) => out[p] = (p.part - 1) * groups + place);
  return out;
}
