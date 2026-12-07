-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.use_catalogue_put_credit_use(r member_credit_uses)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_holding uuid := public.use_catalogue_put_credit(r.credit_id);
  v_day date;
begin
  select (x.starts_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date into v_day
    from public.reservations x join public.workspaces w on w.id = x.workspace_id where x.id = r.reservation_id;
  insert into public.session_entitlement_uses as u
    (workspace_id, entitlement_id, reservation_id, units, period_date, state, given_back_at, legacy)
  values (r.workspace_id, v_holding, r.reservation_id, r.half_days, coalesce(v_day, r.created_at::date),
          case when r.released_at is null then 'used' else 'given_back' end, r.released_at,
          jsonb_build_object('table', 'member_credit_uses', 'id', r.id::text))
  on conflict (workspace_id, (legacy ->> 'table'), (legacy ->> 'id')) where legacy is not null do update
    set units = excluded.units, state = excluded.state, given_back_at = excluded.given_back_at;
end
$function$
