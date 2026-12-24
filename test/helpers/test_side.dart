// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The open business on one of its sides, on a server of a given schema: for the tests of what the test side says.
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_schema_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

/// The line that says where a mail of the test side goes.
final testSideMailLine = find.byKey(const ValueKey('test-side-mail'));

/// The open business is on its test side ('dev') or live ('prod'), and its server answers with [schema].
List<Override> onSide(String environment, {int? schema}) => [
  currentWorkspaceProvider.overrideWith(
    (ref) async => Workspace(
      id: 'ws',
      name: 'Boismont Mobilier',
      countryCode: 'FR',
      currencyCode: 'EUR',
      timezone: 'Europe/Paris',
      inviteCode: 'x',
      environment: environment,
    ),
  ),
  currentWorkspaceSchemaProvider.overrideWithValue(schema),
];

/// Puts the open business of the whole app's tests on one of its sides.
extension SideOfTheBusiness on FakeWorkspaceRepository {
  void setSide(String environment) => workspaces[0] = workspaces[0].copyWith(environment: environment);
}
