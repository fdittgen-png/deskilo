-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one reader is added; the feature registry gains a row)
--
-- #4621: a summary of every business a person runs, the page they open on. my_businesses_summary_v1() answers one
-- row per business where the caller is an active member and owns it, administers it, or holds a right of running it
-- (manageReservations, manageServices, viewFinances):
--   * today's bookings (reservations starting today, not cancelled) and today's sessions (scheduled, when the
--     sessions are on there), today being that business's own day, never the device's;
--   * what is owed to it: the invoices still to collect and, among them, those overdue with their amount, from the
--     same reading as that business's own overview (invoice_dunning_state_core, kpi_overdue_receivables), in its own
--     currency, never added to another's;
--   * withheld: 'not_permitted' when the person may not read its figures, 'not_enabled' when its overview is off;
--   * failed: true when that business could not be read, each business being read on its own, so one never hides the
--     others.
-- The decision lines waiting for the person are read by the app per business, with the inbox's own rule.
-- A delegated assistant reads nothing here; a person reads only their own memberships.

-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('businessesSummary', null, true, true, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

create or replace function public.my_businesses_summary_v1()
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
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
  if auth.uid() is null or public.mcp_is_delegated() then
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
      v_day := (now() at time zone v_ws.zone)::date;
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
          cross join lateral public.invoice_dunning_state_core(i.id, now()) s(state)
         where i.workspace_id = v_ws.id and i.voided_at is null and i.kind <> 'settlement' and i.total_cents > 0;
      end if;
      v_row := v_row || jsonb_build_object(
        'withheld', v_withheld,
        'unpaid_count', v_unpaid,
        'overdue_count', (v_overdue ->> 'count')::int,
        'overdue_minor', (v_overdue ->> 'value')::bigint,
        'overdue_quality', coalesce(v_overdue -> 'quality', '[]'::jsonb));
    exception when sqlstate 'P0001' or sqlstate '22023' or sqlstate '42501' or sqlstate '57014' then
      -- this business could not be read: its card says so, the others are still read
      v_row := jsonb_build_object('workspace_id', v_ws.id, 'name', v_ws.name, 'currency', v_ws.currency,
                                  'failed', true);
    end;
    v_out := v_out || jsonb_build_array(v_row);
  end loop;
  return v_out;
end;
$fn$;
revoke execute on function public.my_businesses_summary_v1() from public, anon;
grant execute on function public.my_businesses_summary_v1() to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1081);
