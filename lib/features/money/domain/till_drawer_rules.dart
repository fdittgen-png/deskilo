// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4367 -- what the drawer's forms check before anything is sent: the shape of what was typed. The server decides the
// rest (a reason not on the list, a limit, a difference that needs its reason); its refusal is said in words as it comes.
import 'purchase.dart';
import 'till_drawer.dart';

/// The field a problem belongs to.
/// The longest name a till takes: the server's own check (`counter_tills`, 0907).
const int kTillNameMaxLength = 60;

enum DrawerField { name, amount, reason, banked, differenceReason }

/// What is wrong with a typed value.
enum DrawerProblem {
  nameMissing,
  amountInvalid,

  /// #4820 -- an amount below zero: said as such, not as one that cannot be read.
  amountNegative,
  amountZero,
  reasonMissing,
  bankedAboveCounted,
  differenceReasonMissing,
  denominationsIncomplete,
}

/// A row of a count by denomination as it was typed: the value of one note or coin and how many; null is not a number.
typedef DenominationRow = ({int? value, int? count});

/// The count the rows describe: null when a row is half typed, a value of zero or below, or the same value twice.
/// Rows left empty (neither typed) are skipped.
Denominations? denominationsOfRows(List<DenominationRow> rows) {
  final counts = <int, int>{};
  for (final r in rows) {
    if (r.value == null && r.count == null) continue;
    final v = r.value;
    final c = r.count;
    if (v == null || c == null || v <= 0 || c < 0 || counts.containsKey(v)) return null;
    counts[v] = c;
  }
  return Denominations(counts);
}

Map<DrawerField, DrawerProblem> checkTillName(String name) => name.trim().isEmpty ? {DrawerField.name: DrawerProblem.nameMissing} : const {};

/// The float of a session: an amount (zero is a float), or the counted rows when the business counts by denomination.
Map<DrawerField, DrawerProblem> checkFloat({required int? amountMinor, required bool byDenomination, required Denominations? denominations}) {
  if (byDenomination && denominations == null) return {DrawerField.amount: DrawerProblem.denominationsIncomplete};
  if (amountMinor == null) return {DrawerField.amount: DrawerProblem.amountInvalid};
  if (amountMinor < 0) return {DrawerField.amount: DrawerProblem.amountNegative};
  return const {};
}

/// A cash entry: an amount above zero and a reason chosen from the list.
Map<DrawerField, DrawerProblem> checkCashEntry({required int? amountMinor, required String? reason}) => {
  if (amountMinor == null) DrawerField.amount: DrawerProblem.amountInvalid else if (amountMinor <= 0) DrawerField.amount: DrawerProblem.amountZero,
  if (reason == null || reason.trim().isEmpty) DrawerField.reason: DrawerProblem.reasonMissing,
};

/// The count at the close. [expectedMinor] is known only to someone who may see it; without it the difference is the
/// server's to find and a reason is asked for when it says so. [bankedMinor] is null when what was typed cannot be read
/// (none typed is 0).
Map<DrawerField, DrawerProblem> checkClose({
  required int? countedMinor,
  required int? bankedMinor,
  required bool byDenomination,
  required Denominations? denominations,
  required int? expectedMinor,
  required String differenceReason,
}) {
  if (byDenomination && denominations == null) return {DrawerField.amount: DrawerProblem.denominationsIncomplete};
  if (countedMinor == null) return {DrawerField.amount: DrawerProblem.amountInvalid};
  if (countedMinor < 0) return {DrawerField.amount: DrawerProblem.amountNegative};
  return {
    // #4633 -- an amount that cannot be read says so; one above the counted cash says that
    // #4820 -- null: what was typed cannot be read; below zero is said as such
    if (bankedMinor == null) DrawerField.banked: DrawerProblem.amountInvalid
    else if (bankedMinor < 0) DrawerField.banked: DrawerProblem.amountNegative
    else if (bankedMinor > countedMinor) DrawerField.banked: DrawerProblem.bankedAboveCounted,
    if (expectedMinor != null && expectedMinor != countedMinor && differenceReason.trim().isEmpty) DrawerField.differenceReason: DrawerProblem.differenceReasonMissing,
  };
}

/// The most purchases a paid-out lists at once: the newest ones, or the newest that match what is typed (#4632).
const int paidOutPurchasesListed = 30;

/// #4367 -- what a paid-out offers to name the purchase it paid with: nothing where the business keeps no purchases, a
/// refusal said in words where this person may not read them, else the purchases it may name (perhaps none).
class PaidOutPurchases {
  const PaidOutPurchases.off() : shown = false, readable = false, choices = const [], supplierNames = const {};

  const PaidOutPurchases.notReadable() : shown = true, readable = false, choices = const [], supplierNames = const {};

  /// A bill or a member's receipt in the drawer's [currency], neither rejected nor cancelled, newest first as [purchases]
  /// lists them, each found by its supplier's name ([supplierNames], by id) or its reference (#4632). The server checks
  /// the document is the business's.
  PaidOutPurchases.of(List<PurchaseSummary> purchases, String currency, {this.supplierNames = const {}})
    : shown = true,
      readable = true,
      choices = [
        for (final p in purchases)
          if (p.currency == currency &&
              p.kind != PurchaseKind.creditNote &&
              !p.withdrawn &&
              p.state != PurchaseState.rejected &&
              p.state != PurchaseState.cancelled)
            p,
      ];

  final bool shown;
  final bool readable;
  final List<PurchaseSummary> choices;

  /// #4632 -- the suppliers' names by id; one not read leaves the purchase found by its reference.
  final Map<String, String> supplierNames;
}

/// #4418 -- the reason of a refused close (DKL12/DKL13) when the count differs and the difference needs its reason.
const drawerRefusalDifferenceReason = 'difference_reason';
