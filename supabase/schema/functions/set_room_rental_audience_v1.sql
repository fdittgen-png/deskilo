-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_room_rental_audience_v1(p_workspace_id uuid, p_rental_id uuid, p_audience jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r public.room_rentals; e jsonb;
begin
  perform public.room_actor(p_workspace_id);
  select * into r from public.room_rentals where id = p_rental_id and workspace_id = p_workspace_id for update;
  if r.id is null then raise exception 'unknown rental'; end if;
  if jsonb_typeof(coalesce(p_audience, '[]'::jsonb)) <> 'array' then raise exception 'the audience is a list'; end if;
  -- #4042: plans are retired; a plan the audience named already stays
  if exists (select 1 from jsonb_array_elements(coalesce(p_audience, '[]'::jsonb)) asked(entry)
              where (asked.entry->>'plan_id') is not null
                and not exists (select 1 from public.room_rental_audience a
                                 where a.rental_id = r.id and a.plan_id = (asked.entry->>'plan_id')::uuid)) then
    raise exception 'a room no longer opens to a plan' using errcode = 'DKP02';
  end if;
  delete from public.room_rental_audience where rental_id = r.id;
  for e in select * from jsonb_array_elements(coalesce(p_audience, '[]'::jsonb)) loop
    if num_nonnulls(e->>'role_id', e->>'plan_id', e->>'member_id') <> 1 then
      raise exception 'each audience entry names one role, one plan or one member';
    end if;
    if (e->>'role_id') is not null and not exists (select 1 from public.workspace_roles x where x.id = (e->>'role_id')::uuid and x.workspace_id = p_workspace_id)
       or (e->>'plan_id') is not null and not exists (select 1 from public.plans x where x.id = (e->>'plan_id')::uuid and x.workspace_id = p_workspace_id)
       or (e->>'member_id') is not null and not exists (select 1 from public.members x where x.id = (e->>'member_id')::uuid and x.workspace_id = p_workspace_id) then
      raise exception 'an audience entry is not of this space';
    end if;
    insert into public.room_rental_audience (workspace_id, rental_id, role_id, plan_id, member_id)
    values (p_workspace_id, r.id, (e->>'role_id')::uuid, (e->>'plan_id')::uuid, (e->>'member_id')::uuid);
  end loop;
  update public.room_rentals set revision = revision + 1 where id = r.id returning * into r;
  return public.room_rental_json(r);
end;
$function$
