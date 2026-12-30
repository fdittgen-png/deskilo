-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.party_link_hours_v1(p_workspace_id uuid, p_host_workspace_id uuid, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tz text;
begin
  if not public.billing_customers_readable(p_workspace_id) then
    raise exception 'only whoever reads the business''s customers reads the hours shared with it' using errcode = 'DKN01';
  end if;
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then
    raise exception 'a span of at most a year' using errcode = 'DKU07';
  end if;
  if not exists (select 1 from public.party_links l
                  where l.workspace_id = p_host_workspace_id and l.target_workspace_id = p_workspace_id
                    and l.subject_kind = 'teacher' and l.state = 'confirmed' and l.hours_shared_at is not null) then
    raise exception 'unknown link subject' using errcode = 'DKU04';
  end if;
  select w.timezone into v_tz from public.workspaces w where w.id = p_host_workspace_id;
  return coalesce((
    with shared as materialized (
      select l.id, l.practitioner_id, p.display_name, public.party_link_hours_from(l) as since, public.party_link_hours_missing(l) as missing
        from public.party_links l join public.session_practitioners p on p.id = l.practitioner_id
       where l.workspace_id = p_host_workspace_id and l.target_workspace_id = p_workspace_id
         and l.subject_kind = 'teacher' and l.state = 'confirmed' and l.hours_shared_at is not null
    ), engaged as materialized (
      select l.id as link_id, e.* from public.party_links l cross join lateral public.party_link_engagements(l) e
       where l.id in (select h.id from shared h)
    )
    select jsonb_agg(jsonb_build_object(
             'link_id', h.id, 'teacher', h.display_name, 'shared_from', h.since,
             -- which step is left is the host's business; the one that reads is told that no engagement leads to it
             'missing', case when h.missing = 'chosen_date' then h.missing when h.missing is not null then 'engagement' end,
             'classes', coalesce((
               select jsonb_agg(jsonb_build_object(
                        'day', d.day, 'starts_at', s.starts_at, 'ends_at', s.ends_at,
                        'minutes', (extract(epoch from s.ends_at - s.starts_at) / 60)::int, 'service', sv.name)
                      order by s.starts_at, s.id)
                 from public.sessions s join public.services sv on sv.id = s.service_id
                 cross join lateral (select (s.starts_at at time zone v_tz)::date as day) d
                where s.workspace_id = p_host_workspace_id and s.state = 'completed' and s.ends_at <= public.business_now(p_host_workspace_id)
                  and d.day between greatest(p_from, h.since) and p_to
                  and exists (select 1 from public.session_given_by(s.id) g join engaged e on e.link_id = h.id and e.engagement_id = g.engagement_id
                               where g.practitioner_id = h.practitioner_id and daterange(e.valid_from, e.valid_until, '[)') @> d.day)), '[]'::jsonb))
           order by h.display_name, h.id)
      from shared h), '[]'::jsonb);
end;
$function$
