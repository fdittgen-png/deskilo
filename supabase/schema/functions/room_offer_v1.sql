-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.room_offer_v1(p_workspace_id uuid, p_office_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r public.room_rentals; v_me uuid;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null then raise exception 'not an active member'; end if;
  select * into r from public.room_rentals where office_id = p_office_id and workspace_id = p_workspace_id;
  if r.id is null or r.status <> 'active' or not public.room_audience_has(r.id, v_me) then
    raise exception 'that room is not open to you';
  end if;
  return jsonb_build_object(
    'office_id', r.office_id, 'available_from', r.available_from, 'available_until', r.available_until,
    'currency', r.currency,
    'fees', coalesce((
      select jsonb_agg(jsonb_build_object('unit', pick.unit, 'fee_cents', pick.fee_cents) order by pick.unit)
        from (
          select distinct on (f.unit) f.unit, f.fee_cents
            from public.room_rental_fees f
           where f.rental_id = r.id
             and (f.member_id = v_me
                  or f.plan_id = (select m.plan_id from public.members m where m.id = v_me)
                  or exists (select 1 from public.workspace_role_members rm where rm.member_id = v_me and rm.role_id = f.role_id)
                  or num_nonnulls(f.member_id, f.plan_id, f.role_id) = 0)
           order by f.unit, (f.member_id is not null) desc, (f.role_id is not null) desc,
                    (f.plan_id is not null) desc
        ) pick), '[]'::jsonb));
end;
$function$
