// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person calls a server: by their businesses on it.
import 'package:deskilo/core/data/host_read.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  PersonalSource source(List<String> ids, List<String> labels) =>
      PersonalSource(installationId: 'inst', workspaceIds: ids, labels: labels);

  test('all of its businesses, each name once', () {
    expect(source(['a', 'b'], ['Pézenas', 'Leipzig']).named(), 'Pézenas, Leipzig');
    expect(source(['a', 'b'], ['Studio', 'Studio']).named(), 'Studio');
  });

  test('the one that is looked at, by its own name alone', () {
    expect(source(['a', 'b'], ['Pézenas', 'Leipzig']).named('b'), 'Leipzig');
    expect(source(['a', 'b'], ['Pézenas', 'Leipzig']).named('gone'), 'Pézenas, Leipzig');
    expect(source(['a', 'b'], ['Leipzig']).named('a'), 'Leipzig', reason: 'which of the two is not known');
  });

  test('no name is no name, never an empty one', () {
    expect(source(['a'], const []).named(), isNull);
    expect(source(['a'], const []).named('a'), isNull);
  });
}
