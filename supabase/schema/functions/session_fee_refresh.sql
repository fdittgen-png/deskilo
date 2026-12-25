-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_fee_refresh(p_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  t public.session_fee_statements;
  v_lines jsonb;
  v_gone int;
  v_written int;
begin
  select * into t from public.session_fee_statements x where x.id = p_id;
  select coalesce(jsonb_agg(to_jsonb(f)), '[]'::jsonb) into v_lines from public.session_fee_sessions(t) f where f.settle is null;
  -- a session given under another contract since it was proposed leaves the proposal it was on
  with moved as (
    delete from public.session_fee_lines l
     using jsonb_populate_recordset(null::public.session_fee_lines, v_lines) n
     where l.kind = 'session' and l.session_id = n.session_id and l.practitioner_id = n.practitioner_id and l.statement_id <> t.id
    returning l.statement_id)
  update public.session_fee_statements x set revision = x.revision + 1 where x.id in (select m.statement_id from moved m);
  delete from public.session_fee_lines l
   where l.statement_id = t.id and l.kind = 'session'
     and not exists (select 1 from jsonb_populate_recordset(null::public.session_fee_lines, v_lines) n
                      where n.session_id = l.session_id and n.practitioner_id = l.practitioner_id);
  get diagnostics v_gone = row_count;
  insert into public.session_fee_lines as l (workspace_id, statement_id, kind, session_id, practitioner_id, engagement_id, service_id,
    day, starts_at, minutes, outcome, booked, attended, no_shows, late_cancelled, rule_id, basis, rate_minor, fee_minor,
    share_points, worth_minor, worth_missing)
  select t.workspace_id, t.id, 'session', n.session_id, n.practitioner_id, n.engagement_id, n.service_id, n.day, n.starts_at,
         n.minutes, n.outcome, n.booked, n.attended, n.no_shows, n.late_cancelled, n.rule_id, n.basis, n.rate_minor, n.fee_minor,
         n.share_points, n.worth_minor, n.worth_missing
    from jsonb_populate_recordset(null::public.session_fee_lines, v_lines) n
  on conflict (session_id, practitioner_id) where kind = 'session' do update
     set engagement_id = excluded.engagement_id, service_id = excluded.service_id, day = excluded.day, starts_at = excluded.starts_at,
         minutes = excluded.minutes, outcome = excluded.outcome, booked = excluded.booked, attended = excluded.attended,
         no_shows = excluded.no_shows, late_cancelled = excluded.late_cancelled, rule_id = excluded.rule_id,
         basis = excluded.basis, rate_minor = excluded.rate_minor, fee_minor = excluded.fee_minor,
         share_points = excluded.share_points, worth_minor = excluded.worth_minor, worth_missing = excluded.worth_missing
   where (l.engagement_id, l.service_id, l.day, l.starts_at, l.minutes, l.outcome, l.booked, l.attended, l.no_shows,
          l.late_cancelled, l.rule_id, l.basis, l.rate_minor, l.fee_minor, l.share_points, l.worth_minor, l.worth_missing)
         is distinct from (excluded.engagement_id, excluded.service_id, excluded.day, excluded.starts_at, excluded.minutes,
          excluded.outcome, excluded.booked, excluded.attended, excluded.no_shows, excluded.late_cancelled, excluded.rule_id,
          excluded.basis, excluded.rate_minor, excluded.fee_minor, excluded.share_points, excluded.worth_minor, excluded.worth_missing);
  get diagnostics v_written = row_count;
  if v_gone + v_written = 0 then
    return false;
  end if;
  update public.session_fee_statements x set revision = x.revision + 1 where x.id = t.id;
  return true;
end;
$function$
