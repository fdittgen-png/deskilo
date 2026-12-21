-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_pass_endings_queue(p_limit integer DEFAULT 200)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_count int;
begin
  insert into public.session_notices (workspace_id, kind, booking_id, session_id, entitlement_id, member_id, occasion,
                                      revision, due_at, facts)
  select e.workspace_id, 'session_pass_ending', null, null, e.id, e.member_id, 'u' || e.valid_until, e.revision, now(),
         jsonb_build_object('pass', e.product ->> 'name', 'valid_until', e.valid_until)
    from public.workspaces w
   cross join lateral (select (public.setting_value(w.id, 'sessions.pass_ending_lead_days') #>> '{}')::int as lead,
                              public.workspace_today(w.id) as today) l
    join public.session_entitlements e
      on e.workspace_id = w.id and e.state = 'active' and e.valid_until between l.today and l.today + l.lead
    join public.members m on m.workspace_id = e.workspace_id and m.id = e.member_id
   where l.lead > 0
     and public.feature_effective(w.id, 'sessionNotices') and public.feature_effective(w.id, 'sessionPasses')
     and e.legacy is null and coalesce(e.sessions_left, 1) > 0
     and m.status = 'active' and m.user_id is not null
     and not exists (select 1 from public.session_notices n
                      where n.workspace_id = e.workspace_id and n.entitlement_id = e.id and n.kind = 'session_pass_ending'
                        and n.occasion = 'u' || e.valid_until)
     and not public.session_pass_renewed(e)
   order by e.valid_until, e.id
   limit p_limit
  on conflict do nothing;
  get diagnostics v_count = row_count;
  return v_count;
end;
$function$
