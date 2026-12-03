-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4600 (1064): the turned grids of a till layout -- the phone held wide (phone_wide) and the tablet held tall
-- (tablet_tall) -- are checked like the other sizes: a bad grid, a cell past its grid and two cells on one place are named
-- with where they are; valid turned grids beside the usual ones pass; a size the server does not know is still kept, not
-- judged. Rolled back.
begin;
select plan(5);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.check(p_grids text) returns text language sql as $f$
  select array_to_string(public.till_layout_problems(pg_temp.u(101), 'Front',
    format('{"pages": [{"name": "Sale", "grids": {"phone": {"cols": 4, "rows": 8, "cells": []}, %s}}]}', p_grids)::jsonb, 200), ', ')
$f$;
create or replace function pg_temp.basket(p_col int, p_row int) returns text language sql immutable as $f$
  select format('{"kind": "basket", "col": %s, "row": %s, "col_span": 3, "row_span": 2}', p_col, p_row)
$f$;

select is(pg_temp.check('"phone_wide": {"cols": 8, "rows": 4, "cells": [' || pg_temp.basket(0, 0) || ']}, '
                         || '"tablet_tall": {"cols": 6, "rows": 8, "cells": [' || pg_temp.basket(3, 6) || ']}'), '',
  'valid turned grids beside the usual one pass');
select is(pg_temp.check('"phone_wide": {"cols": 0, "rows": 4, "cells": []}'), 'bad_grid page 0 phone_wide',
  'a turned grid with no columns is named');
select is(pg_temp.check('"tablet_tall": {"cols": 6, "rows": 8, "cells": [' || pg_temp.basket(4, 0) || ']}'),
  'outside_grid page 0 tablet_tall cell 0', 'a cell past the turned grid is named');
select is(pg_temp.check('"tablet_tall": {"cols": 6, "rows": 8, "cells": [' || pg_temp.basket(0, 0) || ', ' || pg_temp.basket(1, 1) || ']}'),
  'overlap page 0 tablet_tall cell 1', 'two cells on one place of a turned grid are named');
select is(pg_temp.check('"watch": {"cols": 0, "rows": 0}'), '', 'a size the server does not know is still kept, not judged');

select * from finish();
rollback;
