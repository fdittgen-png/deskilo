// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4530 (STK-08) -- a till category is a record of the business (`till_categories`, 1019): a code a group or an item
// names, the name the till shows on its chip, and its place in the till's order. An archived category stays on the groups
// and items that hold it and is not offered again; the server takes only an active one, whatever door writes it.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../core/text/collation.dart';

/// The longest name of a till category (`till_categories.name`, 1019).
const int kTillCategoryNameMaxLength = 40;

class TillCategory {
  const TillCategory({
    required this.code,
    required this.name,
    this.position = 0,
    this.archived = false,
  });

  factory TillCategory.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'till_categories');
    return TillCategory(
      code: r.string('code'),
      name: r.string('name'),
      position: r.intOrNull('sort_order') ?? 0,
      archived: r.boolOr('archived', fallback: false),
    );
  }

  /// Stable in the business; what a group or an item stores.
  final String code;
  final String name;
  final int position;
  final bool archived;
}

/// [categories] in the business's order.
List<TillCategory> tillCategoriesInOrder(Iterable<TillCategory> categories) =>
    [...categories]..sort(
      (a, b) => a.position != b.position
          ? a.position.compareTo(b.position)
          : compareNames(a.name, b.name),
    );

/// The categories a group or an item may be given now, in order, and the one it holds ([held]) even when archived, so
/// that a picker shows what is stored.
List<TillCategory> tillCategoriesOffered(
  Iterable<TillCategory> categories, {
  String? held,
}) => [
  for (final c in tillCategoriesInOrder(categories))
    if (!c.archived || c.code == held) c,
];

/// The fields of a category's sheet, as its errors are keyed.
enum TillCategoryField { name }

/// What a category is refused for, before the server sees it.
enum TillCategoryProblem { nameMissing, nameTooLong, nameTaken }

/// A category as written: a name, at most [kTillCategoryNameMaxLength] long, that no other active category of
/// [others] has (compared without case).
Set<TillCategoryProblem> checkTillCategory({
  required String name,
  String? code,
  required Iterable<TillCategory> others,
}) {
  final named = name.trim();
  return {
    if (named.isEmpty) TillCategoryProblem.nameMissing,
    if (named.length > kTillCategoryNameMaxLength)
      TillCategoryProblem.nameTooLong,
    if (named.isNotEmpty &&
        others.any(
          (c) =>
              !c.archived &&
              c.code != code &&
              c.name.toLowerCase() == named.toLowerCase(),
        ))
      TillCategoryProblem.nameTaken,
  };
}

/// The code a new category gets from its [name] in a business holding [taken], as the server makes it (1019): lower case,
/// a run of anything but a letter or a digit one underscore, at most 36 characters, then a number where it is taken.
String tillCategoryCodeOf(String name, {Set<String> taken = const {}}) {
  var base = name
      .trim()
      .toLowerCase()
      .replaceAll(RegExp('[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  if (base.isEmpty) base = 'category';
  if (base.length > 36) base = base.substring(0, 36);
  var code = base;
  for (var n = 2; taken.contains(code); n++) {
    code = '${base}_$n';
  }
  return code;
}
