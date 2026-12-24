// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Writing to a linked business: the one door from a record or a document to the person who agreed to the link.
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../domain/business_link.dart';

/// What a person does over a confirmed link.
class BusinessLinkCommands {
  const BusinessLinkCommands(this._repository);

  final BusinessLinkRepository _repository;

  /// Writes [body] to the person who agreed to the link; the conversation to open.
  Future<CommandOutcome<String>> write(String linkId, String body) =>
      runCommand(() => _repository.write(linkId, body), what: 'linked business not written to');
}
