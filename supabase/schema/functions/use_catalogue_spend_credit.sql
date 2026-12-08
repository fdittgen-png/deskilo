-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.use_catalogue_spend_credit(p_holding session_entitlements, p_reservation_id uuid, p_day date, p_n integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_credit uuid := (p_holding.legacy ->> 'id')::uuid;
  v_id uuid;
begin
  select u.id into v_id from public.member_credit_uses u
   where u.reservation_id = p_reservation_id and u.credit_id = v_credit and u.released_at is null;
  if v_id is not null then
    update public.member_credit_uses set half_days = half_days + p_n where id = v_id;
    return;
  end if;
  v_id := gen_random_uuid();
  insert into public.session_entitlement_uses
    (workspace_id, entitlement_id, reservation_id, units, period_date, state, legacy)
  values (p_holding.workspace_id, p_holding.id, p_reservation_id, p_n, p_day, 'used',
          jsonb_build_object('table', 'member_credit_uses', 'id', v_id::text));
  insert into public.member_credit_uses (id, workspace_id, credit_id, reservation_id, half_days)
  values (v_id, p_holding.workspace_id, v_credit, p_reservation_id, p_n);
end
$function$
