// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person does with a connection to a business on another server. Each command answers done, refused with the
// server's code, or not reached. The text of an invitation is a secret for one use: no trace of these commands names it.
import '../../../core/codes/dk_code.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/data/server_error.dart';
import '../../../core/failure/app_failure.dart';
import '../domain/remote_link.dart';

/// Whether the server refused because the other business says something else than what was shown.
bool remoteCardChanged(Object refusal) => serverErrorCode(refusal) == DkCode.dkr14;

/// Inviting, opening, agreeing, pausing, renewing and ending.
class RemoteLinkCommands {
  const RemoteLinkCommands(this._repository, {this.linksShown = _asRead, this.openedShown = _asRead});

  final RemoteLinkRepository _repository;

  /// What a page shows of the connections and of an opened invitation: while the app is filmed the business is invented.
  final RemoteLinks Function(RemoteLinks links) linksShown;
  final OpenedInvitation Function(OpenedInvitation opened) openedShown;

  /// [read] as it came.
  static T _asRead<T>(T read) => read;

  /// Every connection of [workspaceId] as the server has it now.
  Future<CommandOutcome<RemoteLinks>> read(String workspaceId) =>
      runCommand(() async => linksShown(await _repository.of(workspaceId)), what: 'connections with other servers not read');

  /// Makes an invitation for a supplier or a customer; the same [requestId] again makes no second one.
  Future<CommandOutcome<RemoteInvitation>> invite(String workspaceId, RemoteSide side, String partyId, String requestId) =>
      runCommand(() => _repository.invite(workspaceId, side, partyId, requestId), what: 'no invitation to another server made');

  /// Makes the invitation that gives the connection [linkId] new keys.
  Future<CommandOutcome<RemoteInvitation>> renew(String linkId, String requestId) =>
      runCommand(() => _repository.renew(linkId, requestId), what: 'keys of a connection not renewed');

  /// Asks the other server who is behind the invitation [text].
  Future<CommandOutcome<OpenedInvitation>> open(String workspaceId, String text) =>
      runCommand(() async => openedShown(await _repository.open(workspaceId, text)), what: 'invitation from another server not opened');

  /// Agrees to the invitation [text] for the supplier or customer [partyId].
  Future<CommandOutcome<void>> accept(String workspaceId, String text, RemoteSide side, String partyId, String requestId) =>
      runCommand(
        () => _repository.accept(workspaceId, text, side, partyId, requestId),
        what: 'invitation from another server not accepted',
      );

  /// Agrees to what was shown, named by its fingerprint [seen].
  Future<CommandOutcome<void>> agree(String linkId, String seen) =>
      runCommand(() => _repository.agree(linkId, seen), what: 'connection with another server not agreed to');

  /// Pauses, resumes or ends the connection [linkId].
  Future<CommandOutcome<void>> set(String linkId, RemoteLinkWish wish) =>
      runCommand(() => _repository.setState(linkId, wish), what: 'connection with another server not changed');

  /// Takes the open invitation of [linkId] back.
  Future<CommandOutcome<void>> withdraw(String linkId) =>
      runCommand(() => _repository.withdraw(linkId), what: 'invitation to another server not withdrawn');
}
