// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- the reminder queue's words chosen from its counts, apart from the screen.
import 'package:deskilo/core/ui/kit/result_page.dart' show ResultTone;
import 'package:deskilo/features/money/presentation/invoicing/reminder_queue/reminder_queue_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the result is whole only with nothing unrecorded and no e-mail to decide', () {
    expect(reminderResultTone(unrecorded: 0, toDecide: 0), ResultTone.ok);
    expect(reminderResultTone(unrecorded: 1, toDecide: 0), ResultTone.partial);
    expect(reminderResultTone(unrecorded: 0, toDecide: 2), ResultTone.partial);
  });

  test('the title: nothing left, shared by hand only, or some went by e-mail (#3673)', () {
    expect(reminderResultTitle(shared: 0, emailed: 0), ReminderResultTitle.none);
    expect(reminderResultTitle(shared: 2, emailed: 0), ReminderResultTitle.shared);
    expect(reminderResultTitle(shared: 0, emailed: 1), ReminderResultTitle.sent);
    expect(reminderResultTitle(shared: 3, emailed: 1), ReminderResultTitle.sent);
  });

  test("the main button: the next line, the plain Share while payments are checked (#3913), or Done", () {
    expect(reminderNextWord(hasNext: true, checking: false), ReminderNextWord.next);
    expect(reminderNextWord(hasNext: true, checking: true), ReminderNextWord.next);
    expect(reminderNextWord(hasNext: false, checking: true), ReminderNextWord.checking);
    expect(reminderNextWord(hasNext: false, checking: false), ReminderNextWord.done);
  });
}
