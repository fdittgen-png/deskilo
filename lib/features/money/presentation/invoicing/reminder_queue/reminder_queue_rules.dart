// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- the reminder queue's words chosen from its counts, apart from the screen: the result's tone and title,
// and what the bottom bar's main button says. No widget, no provider.
import '../../../../../core/ui/kit/result_page.dart' show ResultTone;

/// The result is whole only when nothing shared is left unrecorded and no e-mail waits for a decision.
ResultTone reminderResultTone({required int unrecorded, required int toDecide}) =>
    unrecorded == 0 && toDecide == 0 ? ResultTone.ok : ResultTone.partial;

/// The result's title: nothing left the device; letters shared by hand only; or some went by e-mail (#3673).
enum ReminderResultTitle { none, shared, sent }

ReminderResultTitle reminderResultTitle({required int shared, required int emailed}) => shared + emailed == 0
    ? ReminderResultTitle.none
    : emailed == 0
        ? ReminderResultTitle.shared
        : ReminderResultTitle.sent;

/// The bottom bar's main button: share the next line; while payments are being checked (#3913) the plain
/// "Share"; with nothing left, "Done".
enum ReminderNextWord { next, checking, done }

ReminderNextWord reminderNextWord({required bool hasNext, required bool checking}) => hasNext
    ? ReminderNextWord.next
    : checking
        ? ReminderNextWord.checking
        : ReminderNextWord.done;
