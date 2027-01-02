// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The codes of the units a line of an invoice or a quotation is sold in, as the line stores them. What a business adds of
// its own is a LineUnit (line_unit.dart).

/// #4418 -- the built-in unit codes a line's unit is read by: a piece, and a square metre.
const lineUnitPiece = 'piece';
const lineUnitSquareMetre = 'm2';

/// #4418 -- the business units' hour (0951), which the composer's own hour stands for.
const lineUnitHour = 'h';

/// #4817 -- the composer's own units by their code: its hour and its job (its piece is [lineUnitPiece]).
const lineUnitComposerHour = 'hour';
const lineUnitJob = 'job';

/// #5281 -- the composer's day.
const lineUnitDay = 'day';

/// The week, the month, the year and the flat rate a free line may be sold in.
const lineUnitWeek = 'week';
const lineUnitMonth = 'month';
const lineUnitYear = 'year';
const lineUnitFlatRate = 'flat';

/// The UN/ECE code of the flat rate: a lump sum.
const lineUnitFlatRateUnEce = 'LS';

/// One session or appointment, whatever its length: what a service that takes
/// time is sold in when the business names no unit for it.
const lineUnitSession = 'session';

/// The UN/ECE code of a session: a service unit.
const lineUnitSessionUnEce = 'E48';

/// Half a day of a rental; no UN/ECE code names it.
const lineUnitHalfDay = 'half_day';
