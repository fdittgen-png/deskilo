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
    select jsonb_agg(jsonb_build_object(
             'link_id', l.id, 'teacher', p.display_name,
             'classes', coalesce((
               select jsonb_agg(jsonb_build_object(
                        'day', (s.starts_at at time zone v_tz)::date, 'starts_at', s.starts_at, 'ends_at', s.ends_at,
                        'minutes', (extract(epoch from s.ends_at - s.starts_at) / 60)::int, 'service', sv.name)
                      order by s.starts_at, s.id)
                 from public.sessions s join public.services sv on sv.id = s.service_id
                where s.workspace_id = l.workspace_id and exists (select 1 from public.session_leaders t
                    where t.session_id = s.id and t.practitioner_id = l.practitioner_id and t.role = 'teacher')
                  and s.state in ('scheduled', 'held_for_payment', 'completed') and s.ends_at <= now()
                  and (s.starts_at at time zone v_tz)::date between p_from and p_to), '[]'::jsonb))
           order by p.display_name, l.id)
      from public.party_links l join public.session_practitioners p on p.id = l.practitioner_id
     where l.workspace_id = p_host_workspace_id and l.target_workspace_id = p_workspace_id
       and l.subject_kind = 'teacher' and l.state = 'confirmed' and l.hours_shared_at is not null), '[]'::jsonb);
end;
$function$
