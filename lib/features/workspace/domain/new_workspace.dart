// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What one request to create a workspace asks for. Pure Dart.
library;

import 'package:meta/meta.dart';

import 'business_start.dart';
import 'workspace.dart';

/// A workspace to create, with everything it starts with: all of it or nothing.
@immutable
class NewWorkspace {
  const NewWorkspace({
    required this.name,
    required this.countryCode,
    required this.currencyCode,
    required this.timezone,
    required this.requestId,
    this.environment = WorkspaceEnvironment.development,
    this.withTwin = false,
    this.templateId,
    this.start,
  });

  final String name;
  final String countryCode;
  final String currencyCode;
  final String timezone;

  /// The id this creation is known by. The server makes ONE workspace however often the same id is sent, so a retry
  /// after a lost answer sends the same one again: a new id for each attempt would make a second workspace. Null: the
  /// creation cannot be repeated, and carries neither a template nor a [start].
  final String? requestId;

  /// Real, or a place to try things out: the safe answer until somebody says otherwise.
  final WorkspaceEnvironment environment;

  /// Whether the other side of the pair is created at the same time.
  final bool withTwin;

  /// The template the workspace starts from, applied with the creation.
  final String? templateId;

  /// What the business does, its functions, its answers and its place in VAT. It needs a [requestId], and a kind that
  /// changed since it was read is a [BusinessStartProfileChanged].
  final BusinessStart? start;
}
