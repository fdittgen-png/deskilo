// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// The line that [tax] taxes, in a sale that books goods apart from services:
/// two lines of one rate group, each followed by its own tax. Null in every
/// other posting, where the lines of the group are the base together.
PostingLine? ownTaxBaseOf(Posting p, PostingLine tax) {
  if (!p.lines.any((l) => l.role == BookRole.revenueGoods)) return null;
  final at = p.lines.indexWhere((l) => identical(l, tax));
  if (at < 1) return null;
  final before = p.lines[at - 1];
  final sale = before.role == BookRole.revenue || before.role == BookRole.revenueGoods;
  return sale && before.qualifier == tax.qualifier ? before : null;
}
