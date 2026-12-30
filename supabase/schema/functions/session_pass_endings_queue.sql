-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_pass_endings_queue(p_limit integer DEFAULT 200)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_e record;
  v_queued int := 0;
  v_failures jsonb := '[]'::jsonb;
begin
  -- The limit counts what was queued, so that a pass that fails takes no other's place; the days before the end bound what is looked at.
  for v_e in
    select e.workspace_id, e.id, e.member_id, e.valid_until, e.revision, e.product ->> 'name' as pass
      from public.workspaces w
     cross join lateral (select (public.setting_value(w.id, 'sessions.pass_ending_lead_days') #>> '{}')::int as lead,
                                public.workspace_today(w.id) as today) l
      join public.session_entitlements e
        on e.workspace_id = w.id and e.state = 'active' and e.valid_until between l.today and l.today + l.lead
      join public.members m on m.workspace_id = e.workspace_id and m.id = e.member_id
     where l.lead > 0
       and public.feature_effective(w.id, 'sessionNotices') and public.feature_effective(w.id, 'sessionPasses')
       and not public.business_at_rest(w.id) and public.business_job_serves(w.id)
       and e.legacy is null and coalesce(e.sessions_left, 1) > 0
       and m.status = 'active' and m.user_id is not null
       and not exists (select 1 from public.session_notices n
                        where n.workspace_id = e.workspace_id and n.entitlement_id = e.id and n.kind = 'session_pass_ending'
                          and n.occasion = 'u' || e.valid_until)
       and not public.session_pass_renewed(e)
     order by e.valid_until, e.id
  loop
    exit when v_queued >= p_limit;
    begin
      insert into public.session_notices (workspace_id, kind, booking_id, session_id, entitlement_id, member_id, occasion,
                                          revision, due_at, facts)
      values (v_e.workspace_id, 'session_pass_ending', null, null, v_e.id, v_e.member_id, 'u' || v_e.valid_until, v_e.revision,
              public.business_now(v_e.workspace_id),
              jsonb_build_object('pass', v_e.pass, 'valid_until', v_e.valid_until))
      on conflict do nothing;
      if found then v_queued := v_queued + 1; end if;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('pass', v_e.id::text, sqlstate);
    end;
  end loop;
  return jsonb_build_object('queued', v_queued, 'failures', v_failures);
end;
$function$
