// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The time of a line, and the moment at which a business lives its day.

/** The minute of the day in "07:15". */
export const minuteOf = (time) => Number(time.slice(0, 2)) * 60 + Number(time.slice(3));

/** The minute at which the day of [lines] is lived: that of the first who comes in, because the app takes nobody in much earlier. */
export const momentOf = (lines) => minuteOf((lines.find(({ kind }) => kind === 'Check-in') ?? lines[0]).start);
