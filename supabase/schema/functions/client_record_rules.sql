-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.client_record_rules()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_kept text[] := public.system_column_names();
begin
  if tg_op = 'DELETE' then
    -- only as part of removing the business or the customer's row, never on its own
    if pg_trigger_depth() > 1 then
      return old;
    end if;
    raise exception 'a client record keeps its history' using errcode = 'DKO01', detail = 'history_kept';
  end if;
  -- each table's own columns are read only in its own branch: a row of another table has none of them
  if tg_table_name = 'client_records' then
    if (new.workspace_id, new.member_id, new.author_member_id, new.category, new.created_at)
       is not distinct from (old.workspace_id, old.member_id, old.author_member_id, old.category, old.created_at) then
      return new;
    end if;
  elsif tg_table_name = 'client_record_assignments' then
    if (to_jsonb(old) ->> 'ended_at') is null
       and (to_jsonb(new) - 'ended_at' - 'ended_by_member_id' - v_kept)
           is not distinct from (to_jsonb(old) - 'ended_at' - 'ended_by_member_id' - v_kept) then
      return new;
    end if;
  elsif tg_table_name = 'client_record_holds' then
    if (to_jsonb(old) ->> 'released_at') is null
       and (to_jsonb(new) - 'released_at' - 'released_by_member_id' - 'release_reason' - v_kept)
           is not distinct from (to_jsonb(old) - 'released_at' - 'released_by_member_id' - 'release_reason' - v_kept) then
      return new;
    end if;
  end if;
  raise exception 'a client record keeps its history' using errcode = 'DKO01', detail = 'history_kept';
end;
$function$
