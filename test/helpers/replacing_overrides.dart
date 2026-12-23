// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The standard overrides of a test with a few of its own in their place.
import 'package:flutter_riverpod/misc.dart' show Override;

/// The [standard] overrides with [own] in place of the ones for the same providers: a container refuses two overrides of
/// one provider.
List<Override> replacingOverrides(List<Override> standard, List<Override> own) {
  final mine = {for (final o in own) o.origin};
  return [
    for (final o in standard)
      if (!mine.contains(o.origin)) o,
    ...own,
  ];
}
