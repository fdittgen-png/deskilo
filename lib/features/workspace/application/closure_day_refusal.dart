// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../core/codes/pg_code.dart';
import '../../../core/data/server_error.dart';

/// Whether [refused] says that the business is closed on that day already: it has one closure day for a day.
bool closedAlready(Object refused) => serverErrorCode(refused) == PgCode.uniqueViolation;

/// Whether [refused] says that the app has no list of public holidays for the country.
bool noHolidayList(Object refused) => serverErrorCode(refused) == PgCode.invalidParameterValue;
