// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The customer's code on each unit in the Demo: which lines ask for them, the check of a delivery in the server's order and
// with its reasons, and the codes kept on each delivery.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;

import '../../../codes/dk_code.dart';
import 'demo_deliveries_domain.dart';
import 'demo_delivery_store.dart' show demoDeliveryRefused;

/// The article whose units bear a code of the customer, and the customer who asks for it: the mugs of Atelier Lumi, whose
/// order has some left to deliver.
const demoUnitCodedArticle = (customerId: 'demo-customer-lumi', itemId: 'demo-item-mugs');

/// The codes on the units of one Demo business's deliveries.
class DemoUnitCodes {
  /// What was recorded, by document and line.
  final _kept = <String, Map<String, List<DeliveredUnitCodes>>>{};

  /// The codes recorded for the document [sourceId], by line.
  Map<String, List<DeliveredUnitCodes>> of(String sourceId) => _kept[sourceId] ?? const {};

  /// Checks what [sent] names for the quantities [lines] against what the lines [asked] ask, line by line in the order of
  /// their ids as the server does, and answers the codes to keep. Throws the first refusal.
  static Map<String, List<String>> check(
    Map<String, ExactQuantity> lines,
    Map<String, List<String>> sent,
    Map<String, UnitCodesAsked> asked,
  ) {
    final seen = <String>{};
    final keep = <String, List<String>>{};
    for (final line in lines.keys.toList()..sort()) {
      final codes = [for (final code in sent[line] ?? const <String>[]) code.trim()];
      Never refuse(int place, String reason, [Map<String, Object?> more = const {}]) =>
          throw demoDeliveryRefused(DkCode.dkj10, {'line_id': line, 'pick': place, 'reason': reason, ...more});
      final asks = asked[line];
      if (asks == null) {
        if (codes.isNotEmpty) refuse(1, 'unit_codes_not_asked');
        continue;
      }
      // the Demo's units hold whole numbers of each other, so that a count is always told
      if (asks.neededFor(lines[line]!) case UnitCodesCounted(count: final needed)) {
        if (codes.length != needed) refuse(1, 'unit_codes_count', {'named': '${codes.length}', 'needed': '$needed'});
      } else {
        final needed = lines[line]!.micro * asks.codesPerUnit.micro ~/ ExactQuantity.parse('1').micro;
        refuse(1, 'unit_codes_not_whole', {'needed': ExactQuantity.fromMicro(needed).text});
      }
      for (final (i, code) in codes.indexed) {
        if (code.isEmpty) refuse(i + 1, 'unit_code_empty');
        if (code.runes.length > unitCodeMaxLength) refuse(i + 1, 'unit_code_too_long');
        if (!seen.add(code)) refuse(i + 1, 'unit_code_twice', {'code': code});
      }
      keep[line] = codes;
    }
    return keep;
  }

  /// Keeps [codes] on the delivery [deliveryId] of the document [sourceId], made on [day].
  void keep(String sourceId, String deliveryId, DateTime day, Map<String, List<String>> codes) {
    for (final MapEntry(key: line, value: named) in codes.entries) {
      if (named.isEmpty) continue;
      final left = DeliveredUnitCodes(deliveryId: deliveryId, deliveredOn: day, codes: named);
      ((_kept[sourceId] ??= {})[line] ??= []).add(left);
    }
  }
}
