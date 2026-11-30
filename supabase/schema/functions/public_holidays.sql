-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.public_holidays(p_country text, p_year integer)
 RETURNS TABLE(day date, key text)
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  a int; b int; c int; d int; e int; f int; g int; h int;
  i int; k int; l int; m int; mo int; da int; v_easter date;
begin
  a := p_year % 19; b := p_year / 100; c := p_year % 100;
  d := b / 4; e := b % 4; f := (b + 8) / 25; g := (b - f + 1) / 3;
  h := (19 * a + b - d - g + 15) % 30; i := c / 4; k := c % 4;
  l := (32 + 2 * e + 2 * i - h - k) % 7;
  m := (a + 11 * h + 22 * l) / 451;
  mo := (h + l - 7 * m + 114) / 31;
  da := ((h + l - 7 * m + 114) % 31) + 1;
  v_easter := make_date(p_year, mo, da);

  if upper(p_country) = 'FR' then
    -- Alsace-Moselle's Good Friday and 26 December are NOT here. They
    -- are a regional exception to a national list, and this function
    -- takes a country. Named rather than silently wrong (#1274).
    return query select d2.d, d2.k from (values
      (make_date(p_year, 1, 1), 'newYear'), (v_easter + 1, 'easterMonday'),
      (make_date(p_year, 5, 1), 'labourDay'), (make_date(p_year, 5, 8), 'victory1945'),
      (v_easter + 39, 'ascension'), (v_easter + 50, 'whitMonday'),
      (make_date(p_year, 7, 14), 'nationalDay'), (make_date(p_year, 8, 15), 'assumption'),
      (make_date(p_year, 11, 1), 'allSaints'), (make_date(p_year, 11, 11), 'armistice'),
      (make_date(p_year, 12, 25), 'christmas')
    ) as d2(d, k) order by d2.d;
  elsif upper(p_country) = 'DE' then
    -- The federal days only; the Länder differ, and that is out of scope
    -- for the same reason as Alsace-Moselle.
    return query select d2.d, d2.k from (values
      (make_date(p_year, 1, 1), 'newYear'), (v_easter - 2, 'goodFriday'),
      (v_easter + 1, 'easterMonday'), (make_date(p_year, 5, 1), 'labourDay'),
      (v_easter + 39, 'ascension'), (v_easter + 50, 'whitMonday'),
      (make_date(p_year, 10, 3), 'germanUnity'), (make_date(p_year, 12, 25), 'christmas'),
      (make_date(p_year, 12, 26), 'boxingDay')
    ) as d2(d, k) order by d2.d;
  else
    raise exception 'no public-holiday rules for country %', p_country
      using errcode = '22023';
  end if;
end
$function$
