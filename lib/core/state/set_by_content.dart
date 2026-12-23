// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:collection';

/// A set that equals another one holding the same things. A provider that
/// answers with it tells its readers only of a real change: the same content
/// computed anew is the same answer.
class SetByContent<T> extends UnmodifiableSetView<T> {
  SetByContent(super.source);

  @override
  bool operator ==(Object other) =>
      other is SetByContent<T> && other.length == length && containsAll(other);

  @override
  int get hashCode => Object.hashAllUnordered(this);
}
