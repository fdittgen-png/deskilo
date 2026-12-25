-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_kind_listed()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_asked text := btrim(case when tg_table_name = 'services' then to_jsonb(new) ->> 'room_kind' else to_jsonb(new) ->> 'kind' end);
  v_name text;
begin
  if v_asked is null or char_length(v_asked) not between 1 and 40 then return new; end if;
  select k.name into v_name from public.session_room_kinds k
   where k.workspace_id = new.workspace_id and lower(k.name) = lower(v_asked);
  if v_name is null then
    -- two saves at once ask for the same new kind: the second waits here and reads the first one's spelling
    insert into public.session_room_kinds (workspace_id, name) values (new.workspace_id, v_asked) on conflict do nothing;
    select k.name into v_name from public.session_room_kinds k
     where k.workspace_id = new.workspace_id and lower(k.name) = lower(v_asked);
  end if;
  if tg_table_name = 'services' then new.room_kind := v_name; else new.kind := v_name; end if;
  return new;
end;
$function$
