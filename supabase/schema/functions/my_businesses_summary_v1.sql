-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_businesses_summary_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws record;
  v_day date;
  v_start timestamptz;
  v_end timestamptz;
  v_row jsonb;
  v_out jsonb := '[]'::jsonb;
  v_overdue jsonb;
  v_unpaid int;
  v_withheld text;
begin
  -- a personal read across businesses: no one, or an assistant acting for someone, reads nothing
  if auth.uid() is null then
    return v_out;
  end if;
  if public.mcp_is_delegated() then
    return v_out;
  end if;
  for v_ws in
    select w.id, w.name, upper(w.currency_code) as currency, coalesce(nullif(w.timezone, ''), 'UTC') as zone,
           m.is_owner as owner, m.is_admin as admin
      from public.members m
      join public.workspaces w on w.id = m.workspace_id
     where m.user_id = auth.uid() and m.status = 'active'
       and not (w.pair_id is not null and w.environment <> 'prod')
     order by lower(w.name), w.id
  loop
    continue when not (v_ws.owner or v_ws.admin
                       or public.has_permission(v_ws.id, 'manageReservations')
                       or public.has_permission(v_ws.id, 'manageServices')
                       or public.has_permission(v_ws.id, 'viewFinances'));
    begin
      v_day := (public.business_now(v_ws.id) at time zone v_ws.zone)::date;
      v_start := v_day::timestamp at time zone v_ws.zone;
      v_end := (v_day + 1)::timestamp at time zone v_ws.zone;
      v_row := jsonb_build_object(
        'workspace_id', v_ws.id, 'name', v_ws.name, 'currency', v_ws.currency, 'day', v_day,
        'bookings_today', (select count(*) from public.reservations r
                            where r.workspace_id = v_ws.id and r.status in ('reserved', 'checked_in', 'completed')
                              and r.starts_at >= v_start and r.starts_at < v_end),
        'sessions_today', case when public.feature_effective(v_ws.id, 'sessions') then
                            (select count(*) from public.sessions s
                              where s.workspace_id = v_ws.id and s.state = 'scheduled'
                                and s.starts_at >= v_start and s.starts_at < v_end) end,
        'failed', false);
      v_overdue := null; v_unpaid := null; v_withheld := null;
      if not public.kpi_readable(v_ws.id, 'sales.overdue_receivables') then
        v_withheld := 'not_permitted';
      elsif not public.feature_effective(v_ws.id, 'workspaceOverview') then
        v_withheld := 'not_enabled';
      else
        v_overdue := public.kpi_overdue_receivables(v_ws.id, to_char(v_day, 'YYYY-MM'), to_char(v_day, 'YYYY-MM'));
        select count(*) filter (where (s.state ->> 'collectible_cents')::bigint > 0)::int into v_unpaid
          from public.invoices i
          cross join lateral public.invoice_dunning_state_core(i.id, public.business_now(v_ws.id)) s(state)
         where i.workspace_id = v_ws.id and i.voided_at is null and i.settled_by_invoice_id is null and i.total_cents > 0;
      end if;
      v_row := v_row || jsonb_build_object(
        'withheld', v_withheld,
        'unpaid_count', v_unpaid,
        'overdue_count', (v_overdue ->> 'count')::int,
        'overdue_minor', (v_overdue ->> 'value')::bigint,
        'overdue_quality', coalesce(v_overdue -> 'quality', '[]'::jsonb));
    exception when sqlstate 'P0001' or sqlstate '22023' or sqlstate '42501' then
      -- this business could not be read: its card says so, the others are still read
      v_row := jsonb_build_object('workspace_id', v_ws.id, 'name', v_ws.name, 'currency', v_ws.currency,
                                  'failed', true);
    end;
    v_out := v_out || jsonb_build_array(v_row);
  end loop;
  return v_out;
end;
$function$
