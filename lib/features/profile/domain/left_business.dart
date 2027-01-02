// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A business the person has left, where something about them is still kept.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// One such business, as the person's own data names it.
class LeftBusiness {
  const LeftBusiness({required this.id, required this.name, this.test = false});

  /// One row of my_left_businesses_v1.
  factory LeftBusiness.fromJson(Map<String, dynamic> json) {
    final r = JsonReader(json, context: 'my_left_businesses_v1');
    return LeftBusiness(id: r.string('workspace_id'), name: r.string('name'), test: json['environment'] == 'dev');
  }

  final String id;
  final String name;

  /// Whether it is the test side of a business.
  final bool test;
}
