-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_change_item_check(p_item jsonb, p_position integer)
 RETURNS void
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
begin
  if jsonb_typeof(p_item) <> 'object'
     or coalesce(p_item ->> 'kind', '') not in ('entry', 'exception')
     or (p_item ->> 'kind' = 'entry' and (jsonb_typeof(p_item -> 'entry') is distinct from 'object'
         or ((p_item ->> 'entry_id') is not null and (p_item ->> 'expected_revision') is null)))
     or ((p_item ->> 'from') is not null and (p_item ->> 'kind' <> 'entry' or (p_item ->> 'entry_id') is null))
     or (p_item ->> 'kind' = 'exception' and ((p_item ->> 'entry_id') is null or (p_item ->> 'expected_revision') is null
         or (p_item ->> 'recurrence_date') is null
         or coalesce(jsonb_typeof(p_item -> 'change'), 'null') not in ('object', 'null')))
     or coalesce(jsonb_typeof(p_item -> 'entry' -> 'leaders'), 'null') not in ('array', 'null')
     or coalesce(jsonb_typeof(p_item -> 'change' -> 'leaders'), 'null') not in ('array', 'null')
     or coalesce(p_item ->> 'booked', 'keep') not in ('keep', 'move', 'cancel') then
    raise exception 'change % of the draft cannot be read', p_position using errcode = 'DKO01',
          detail = 'item_malformed', hint = 'item:' || p_position;
  end if;
end;
$function$
