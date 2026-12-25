// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The levels of a business's classes: those its services are written with, offered where a service chooses its own.
import '../../../core/text/collation.dart' show compareNames;
import 'service_item.dart';

/// The levels the active [services] use, by name. Spellings that differ by letter case or blanks at the ends are one level,
/// written as most services write it, and as the first by name where two are as frequent.
List<String> levelsInUse(Iterable<ServiceItem> services) {
  final spellings = <String, Map<String, int>>{};
  for (final s in services) {
    final level = s.session.level.trim();
    if (!s.active || level.isEmpty) continue;
    (spellings[level.toLowerCase()] ??= {}).update(level, (n) => n + 1, ifAbsent: () => 1);
  }
  return [
    for (final uses in spellings.values)
      (uses.entries.toList()..sort((a, b) => a.value != b.value ? b.value - a.value : compareNames(a.key, b.key))).first.key,
  ]..sort(compareNames);
}
