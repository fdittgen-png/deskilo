-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reject_customer_subject()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member uuid := (to_jsonb(new) ->> tg_argv[0])::uuid;
begin
  if tg_table_name = 'reservations' and coalesce((to_jsonb(new) ->> 'rented')::boolean, false) then
    return new;
  end if;
  if v_member is not null and exists (
       select 1 from public.members m where m.id = v_member
          and (m.status = 'customer'
               -- employment and what was agreed as a member are not taken away: these places alone would let them in again
               or (tg_table_name in ('reservations', 'reservation_requests', 'member_badges', 'guest_passes', 'invitations')
                   and public.former_member_is_customer(m)))) then
    raise exception 'a billing customer holds no booking, badge, role or community place'
      using errcode = 'DKU01';
  end if;
  return new;
end
$function$
