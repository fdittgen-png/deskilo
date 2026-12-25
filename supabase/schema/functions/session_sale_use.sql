-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_sale_use(p_use_id uuid, p_before integer, p_basis text, p_until timestamp with time zone DEFAULT 'infinity'::timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  u public.session_entitlement_uses;
  e public.session_entitlements;
  v_left bigint;
  v_currency text;
begin
  select * into strict u from public.session_entitlement_uses x where x.id = p_use_id;
  select * into strict e from public.session_entitlements x where x.id = u.entitlement_id;
  begin
    if p_before is null and e.source_kind not in ('grant', 'migrated') then
      return;
    end if;
    select s.left_minor, s.currency into v_left, v_currency from public.session_sale_state(u.workspace_id, e.id, null, p_until) s;
    perform public.session_sale_row(u.workspace_id, 'pass', e.id, e.source_invoice_id, u.id, u.booking_id, 'use',
      case when e.source_kind = 'grant' or v_left is null then 0
           when p_before <= u.units then greatest(v_left, 0)
           else greatest(v_left, 0) / p_before * u.units end,
      v_currency, case when v_left is null then 'open' when e.source_kind = 'grant' then 'granted' else p_basis end);
  exception when raise_exception or integrity_constraint_violation or data_exception then
    -- an amount nobody can work out never refuses the booking: the use stands open, and the figure says so
    perform public.session_sale_row(u.workspace_id, 'pass', e.id, null, u.id, u.booking_id, 'use', 0, null, 'open');
  end;
end
$function$
