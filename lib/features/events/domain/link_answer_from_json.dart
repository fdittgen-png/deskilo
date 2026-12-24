// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the notice of an answered link says beyond its type, read from its payload: the answer, and which record it is on.
import 'workspace_event.dart';

/// How a link was answered; a word this app does not know is [unknown].
enum LinkAnswer { confirmed, refused, unknown }

/// What the answered link is on: a record of this business, or the [opposite] link of one it was asked for.
enum AnsweredLink { customer, supplier, teacher, opposite, unknown }

/// The answer [event] tells; null for the notice that asks for one.
({LinkAnswer answer, AnsweredLink link})? linkAnswerOf(WorkspaceEvent event) => switch (event.payload['answer']) {
  null => null,
  final word => (
    answer: LinkAnswer.values.asNameMap()[word] ?? LinkAnswer.unknown,
    link: AnsweredLink.values.asNameMap()[event.payload['subject_kind']] ?? AnsweredLink.unknown,
  ),
};
