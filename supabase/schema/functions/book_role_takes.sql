-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.book_role_takes(p_role text, p_type text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when p_role ~ '^cash_reason:[A-Za-z0-9_.-]{1,40}$' then p_type <> 'income'
              -- capital, or what the business owes its partners; ':-' is how the books ask for the role itself
              when p_role ~ '^own_money(:(in|out|-))?$' then p_type in ('equity', 'liability') else p_type = public.book_role_account_type(p_role) end;
$function$
