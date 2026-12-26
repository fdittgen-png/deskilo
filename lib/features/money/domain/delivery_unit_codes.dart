// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The customer's own code on each unit of a delivery: how many a line needs for its quantity, what a person entered, and
// what stands on a delivery made. They are the customer's numbering, any text: nothing here looks one up.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;

/// The longest code the server keeps, in characters.
const unitCodeMaxLength = 96;

/// How many codes a quantity needs.
sealed class UnitCodeNeed {
  const UnitCodeNeed();
}

/// Exactly [count] codes.
final class UnitCodesCounted extends UnitCodeNeed {
  const UnitCodesCounted(this.count);
  final int count;
}

/// The quantity ends within a unit, and a part of a unit bears no code.
final class UnitCodesOfPart extends UnitCodeNeed {
  const UnitCodesOfPart();
}

/// It cannot be told here: the server decides.
final class UnitCodesUntold extends UnitCodeNeed {
  const UnitCodesUntold();
}

/// What a line asks for: [codesPerUnit] codes for one unit of the line, counted in [unit].
class UnitCodesAsked {
  const UnitCodesAsked({required this.codesPerUnit, this.unit = ''});

  final ExactQuantity codesPerUnit;
  final String unit;

  static final _one = ExactQuantity.parse('1').micro;

  /// How many codes [quantity] of the line needs, rounded to six decimals as the server rounds it. A factor that uses its
  /// last decimal may be a rounded one (a third is 0.333333): then the answer is told only when no whole number is near.
  UnitCodeNeed neededFor(ExactQuantity quantity) {
    final product = quantity.micro * codesPerUnit.micro;
    final whole = _one * _one;
    if (codesPerUnit.micro.remainder(BigInt.from(10)) != BigInt.zero) {
      final over = product.remainder(whole);
      final off = over * BigInt.two > whole ? whole - over : over;
      return off * BigInt.two <= quantity.micro + _one ? const UnitCodesUntold() : const UnitCodesOfPart();
    }
    final rounded = (product * BigInt.two + _one) ~/ (_one * BigInt.two);
    return rounded.remainder(_one) == BigInt.zero ? UnitCodesCounted((rounded ~/ _one).toInt()) : const UnitCodesOfPart();
  }
}

/// The codes that stand on the delivery [deliveryId] for one line, in the order they were read.
class DeliveredUnitCodes {
  const DeliveredUnitCodes({required this.deliveryId, required this.codes, this.deliveredOn});

  final String deliveryId;
  final DateTime? deliveredOn;
  final List<String> codes;
}

/// Why an entered code cannot stand on a unit.
enum UnitCodeProblem { twice, tooLong }

/// The codes entered for one delivery, by line. A code that cannot stay is kept and marked, so that a pasted list is never
/// shortened without a word.
class UnitCodeEntries {
  final _codes = <String, List<String>>{};

  /// Those of the line [lineId], in their order.
  List<String> of(String lineId) => List.unmodifiable(_codes[lineId] ?? const <String>[]);

  /// Takes [text] for [lineId]: one code, or one for each line of a pasted list. Blank lines are none.
  void take(String lineId, String text) {
    final read = [
      for (final part in text.split(RegExp(r'[\r\n]+')))
        if (part.trim() case final code when code.isNotEmpty) code,
    ];
    if (read.isNotEmpty) (_codes[lineId] ??= []).addAll(read);
  }

  /// Takes out the code at [index] of [lineId].
  void dropAt(String lineId, int index) => _codes[lineId]?.removeAt(index);

  /// What is wrong with each code of the [lines] delivered now, by line and index. Of two equal codes the later one is
  /// marked, also when they stand on two lines.
  Map<({String lineId, int index}), UnitCodeProblem> problems(Iterable<String> lines) {
    final seen = <String>{};
    return {
      for (final line in lines)
        for (final (i, code) in of(line).indexed)
          if (code.runes.length > unitCodeMaxLength)
            (lineId: line, index: i): UnitCodeProblem.tooLong
          else if (!seen.add(code))
            (lineId: line, index: i): UnitCodeProblem.twice,
    };
  }
}
