-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.book_period_dated_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_day date;
  v_what text := 'payment';
begin
  if tg_table_name = 'stock_movements' then
    v_day := public.book_local_day(new.workspace_id, new.occurred_at);
    v_what := 'movement';
  elsif tg_table_name = 'events' then
    if coalesce(new.payload ->> 'paid_on', '') ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then
      v_day := (new.payload ->> 'paid_on')::date;
    end if;
  elsif tg_table_name = 'ledger_entries' then
    v_day := new.occurred_on;
  else
    v_day := new.reported_paid_on;
  end if;
  if v_day is not null
     and (v_day <> public.book_local_day(new.workspace_id, public.business_now(new.workspace_id)) or public.workspace_was_dated(new.workspace_id))
     and public.book_period_closed(new.workspace_id, v_day) then
    raise exception 'this % is dated inside a closed period of the books: it is booked in the open period', v_what
      using errcode = 'DKB08', detail = jsonb_build_object('day', v_day, 'what', v_what)::text;
  end if;
  return new;
end;
$function$
