// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The time of a line, and the moment at which a business lives its day.

/** The minute of the day in "07:15". */
export const minuteOf = (time) => Number(time.slice(0, 2)) * 60 + Number(time.slice(3));

/** The minute at which the day of [lines] is lived: that of the first who comes in or of a class, because the app takes nobody in much earlier. */
export const momentOf = (lines) => minuteOf((lines.find(({ kind }) => kind === 'Check-in' || kind === 'Attendance') ?? lines[0]).start);

/** Whether somebody of [lines] comes in at an hour before which the app takes nobody in. */
export const awaitsPeople = (lines) => lines.some(({ kind }) => kind === 'Check-in' || kind === 'Attendance');

/** The minute that was chosen with the last date of the business [id], or undefined where [book] does not say it. */
export const minuteOn = (book, id) => [...book.entries].filter(([key, { state }]) => key.startsWith('day/' + id + '/') && state === 'done').at(-1)?.[1].gave?.minute;

/** The day on which the business [id] stands, by the last choice of a date that [book] knows, or undefined. */
export function standsOn(book, id) {
  const last = [...book.entries].filter(([key, { state }]) => key.startsWith('day/' + id + '/') && state === 'done').at(-1);
  return last?.[0].split('/')[2];
}

/**
 * The minute to choose for [date] of the business [id] when [wanted] is the one of its lines: after every minute that was
 * chosen on that day before. A time that stands still is put back to the beginning of its minute when it is chosen again, and
 * what is made then is older than what was made before: a payment made after a bill would count as one from before it.
 */
export function minuteAfter(book, id, date, wanted) {
  const before = [...book.entries].filter(([key, { state }]) => key.startsWith('day/' + id + '/' + date) && state === 'done').map(([, { gave }]) => gave?.minute ?? -1);
  return Math.min(Math.max(wanted, ...before.map((minute) => minute + 1)), 1439);
}
