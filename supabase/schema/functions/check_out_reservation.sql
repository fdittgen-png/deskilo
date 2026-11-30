-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.check_out_reservation(p_reservation_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_res public.reservations;
  v_own boolean;
  v_rules jsonb;
begin
  select r.* into v_res from public.reservations r
    where r.id = p_reservation_id for update;
  if v_res.id is null then raise exception 'not your reservation' using errcode = 'DKK29'; end if;
  select exists (
    select 1 from public.members m
    where m.id = v_res.member_id and m.user_id = auth.uid()
  ) into v_own;
  if not v_own then
    -- #600: admins may check a member out only when the owner switched
    -- the admin_check_out policy on.
    select w.booking_rules into v_rules
      from public.workspaces w where w.id = v_res.workspace_id;
    if not (public.has_permission(v_res.workspace_id, 'manageReservations')
            and coalesce(v_rules->>'admin_check_out', 'false') = 'true') then
      raise exception 'not your reservation' using errcode = 'DKK29';
    end if;
  end if;
  if v_res.status <> 'checked_in' then raise exception 'not checked in' using errcode = 'DKK25'; end if;
  perform public.complete_check_out(p_reservation_id);
end;
$function$
