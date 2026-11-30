-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_till_frozen_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_state text;
begin
  if tg_op = 'DELETE' and pg_trigger_depth() > 1 and not exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
    return old;
  end if;
  if tg_table_name = 'counter_till_sessions' then
    if tg_op = 'DELETE' or old.state = 'closed' then
      -- the day close stamps a closed session once: nothing else changes
      if tg_op = 'UPDATE' and old.state = 'closed' and old.day_close_id is null and new.day_close_id is not null
         and (to_jsonb(new) - public.system_column_names() - 'day_close_id') = (to_jsonb(old) - public.system_column_names() - 'day_close_id') then
        return new;
      end if;
      raise exception 'a till session is never edited or deleted once opened' using errcode = 'DKL03';
    end if;
    return new;
  elsif tg_table_name = 'counter_cash_entries' then
    if tg_op = 'DELETE' then
      raise exception 'a cash entry is never deleted' using errcode = 'DKL03';
    end if;
    raise exception 'a cash entry is never edited' using errcode = 'DKL03';
  else
    raise exception 'a day close is never edited or deleted' using errcode = 'DKL03';
  end if;
end;
$function$
