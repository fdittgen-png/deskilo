// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- the context thread's rules, apart from its state: when a new message is read as it lands, when older
// messages may be asked for, which messages the sender may delete, and which workspaces references may speak
// about. No widget, no provider.
import '../../../domain/messenger.dart';

/// A message that lands while the thread is open is read as it lands (the first page is not a landing).
bool messagesLanded({required int before, required int after}) => after > before && before > 0;

/// A full page means there may be older messages; a space thread lists its own way.
bool offersEarlierMessages(MessageContextKind kind, {required bool fullPage}) =>
    fullPage && kind != MessageContextKind.space;

/// The sender may delete their own account or group message; notices and other kinds stay.
bool deletableByMe(ContextMessage message) =>
    message.mine && (message.kind == MessageKind.accountMessage || message.kind == MessageKind.groupMessage);

/// References only point at a workspace both people belong to (0381): mine, in my order, that are [shared].
List<T> referenceWorkspaces<T>(List<T> mine, {required Set<String> shared, required String Function(T) idOf}) =>
    [for (final w in mine) if (shared.contains(idOf(w))) w];
