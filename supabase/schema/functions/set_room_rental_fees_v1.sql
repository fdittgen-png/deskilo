-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_room_rental_fees_v1(p_workspace_id uuid, p_rental_id uuid, p_fees jsonb)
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
  if jsonb_typeof(coalesce(p_fees, '[]'::jsonb)) <> 'array' then raise exception 'the fees are a list'; end if;
  -- #4042: plans are retired; a plan the fees named already stays
  if exists (select 1 from jsonb_array_elements(coalesce(p_fees, '[]'::jsonb)) asked(entry)
              where (asked.entry->>'plan_id') is not null
                and not exists (select 1 from public.room_rental_fees f
                                 where f.rental_id = r.id and f.plan_id = (asked.entry->>'plan_id')::uuid)) then
    raise exception 'a room no longer opens to a plan' using errcode = 'DKP02';
  end if;
  delete from public.room_rental_fees where rental_id = r.id;
  for e in select * from jsonb_array_elements(coalesce(p_fees, '[]'::jsonb)) loop
    if (e->>'unit') not in ('half_day', 'hour', 'day') then raise exception 'unknown fee unit'; end if;
    if coalesce((e->>'fee_cents')::bigint, -1) < 0 then raise exception 'a fee is zero or more'; end if;
    if num_nonnulls(e->>'role_id', e->>'plan_id', e->>'member_id') > 1 then
      raise exception 'a fee names at most one role, plan or member';
    end if;
    if (e->>'role_id') is not null and not exists (select 1 from public.workspace_roles x where x.id = (e->>'role_id')::uuid and x.workspace_id = p_workspace_id)
       or (e->>'plan_id') is not null and not exists (select 1 from public.plans x where x.id = (e->>'plan_id')::uuid and x.workspace_id = p_workspace_id)
       or (e->>'member_id') is not null and not exists (select 1 from public.members x where x.id = (e->>'member_id')::uuid and x.workspace_id = p_workspace_id) then
      raise exception 'a fee entry is not of this space';
    end if;
    insert into public.room_rental_fees (workspace_id, rental_id, unit, fee_cents, role_id, plan_id, member_id)
    values (p_workspace_id, r.id, e->>'unit', (e->>'fee_cents')::bigint,
            (e->>'role_id')::uuid, (e->>'plan_id')::uuid, (e->>'member_id')::uuid);
  end loop;
  update public.room_rentals set revision = revision + 1 where id = r.id returning * into r;
  return public.room_rental_json(r);
end;
$function$
