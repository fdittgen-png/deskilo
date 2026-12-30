-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.client_record_disposal_judge(p_workspace_id uuid, p_day date, p_record_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(record_id uuid, member_id uuid, category text, state text, created_at timestamp with time zone, revision integer, note_revisions integer, policy_id uuid, policy_name text, policy_version integer, policy_version_now integer, action text, cause text, due_on date, verdict text, held boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select r.id, r.member_id, r.category, r.state, r.created_at, r.revision, n.revisions, p.id, p.name,
         r.retention_policy_version, p.version,
         case when r.erase_asked_at is not null then 'erase' else p.end_action end,
         case when r.erase_asked_at is not null then 'membership_erasure' else 'policy' end,
         d.due_on,
         case when r.erase_asked_at is not null then 'due'
              when p.id is null then 'no_policy'
              when p.retired_at is not null then 'policy_retired'
              when p.effective_from > p_day then 'policy_not_in_force'
              -- the terms of the version the record names are not kept, so those of now are not taken for them
              when p.version <> r.retention_policy_version then 'policy_changed'
              -- archived as its policy ends it: nothing is left to do
              when r.state = 'archived' and p.end_action = 'archive' then 'not_due'
              when p.period_months is null then 'no_period'
              when p.clock_start = 'last_contact' and s.to_come then 'not_due'
              when d.due_on <= p_day then 'due'
              else 'not_due' end,
         public.client_record_held(r.workspace_id, r.id)
    from public.client_records r
    join public.workspaces w on w.id = r.workspace_id
    left join public.retention_policies p on p.id = r.retention_policy_id and p.workspace_id = r.workspace_id
   cross join lateral (select count(*)::integer as revisions, max(x.written_at) as last_at
                         from public.client_record_note_revisions x where x.record_id = r.id) n
    -- the client's sessions kept: booked and not cancelled, in a session that is neither a draft, cancelled nor expired
   cross join lateral (select coalesce(bool_or(x.ends_at > public.business_now(x.workspace_id)), false) as to_come, max(x.ends_at) as last_end
                         from public.session_bookings b
                         join public.sessions x on x.workspace_id = b.workspace_id and x.id = b.session_id
                        where b.workspace_id = r.workspace_id and b.member_id = r.member_id
                          and b.state in ('booked', 'held', 'attended', 'no_show')
                          and x.state not in ('draft', 'cancelled', 'expired')) s
    -- days are counted in the business's own clock
   cross join lateral (select (coalesce(r.erase_asked_at,
                                        case when p.clock_start = 'last_contact' then greatest(r.created_at, n.last_at, s.last_end)
                                             else r.created_at end)
                               at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date as start_on) c
   cross join lateral (select case when r.erase_asked_at is not null then c.start_on
                                   else (c.start_on + make_interval(months => p.period_months))::date end as due_on) d
   where r.workspace_id = p_workspace_id and (p_record_id is null or r.id = p_record_id)
     and r.state <> 'anonymised'
$function$
