-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_sale_scope(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone, p_by text)
 RETURNS TABLE(measure text, ref uuid, at timestamp with time zone, kind text, amount_minor bigint, currency text, session_ids uuid[], number text, open boolean, keys text[])
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with named as materialized (
    select distinct k.key from public.session_kpi_scope(p_workspace_id, p_from, p_to, null, null) s
     cross join unnest(s.teacher_keys) k(key) where p_by = 'practitioner'
  ), facts as materialized (
    select * from public.session_sale_facts(p_workspace_id, p_from, p_to)
  ), classes as materialized (
    select s.id, case p_by
             when 'service' then array[s.service_id::text]
             when 'room' then array[coalesce(s.room_id::text, 'none')]
             when 'weekday' then array[extract(isodow from l.at)::int::text]
             when 'hour' then array[extract(hour from l.at)::int::text]
             when 'practitioner' then (select coalesce(array_agg(distinct case when n.key is null then 'others' else n.key end), array['none'])
                                         from public.session_given_by(s.id) g left join named n on n.key = g.practitioner_id::text) end as keys
      from public.sessions s join public.workspaces w on w.id = s.workspace_id
      cross join lateral (select s.starts_at at time zone coalesce(nullif(w.timezone, ''), 'UTC') as at) l
     where p_by is not null and s.workspace_id = p_workspace_id and s.id in (select unnest(f.session_ids) from facts f)
  )
  select f.*, case when p_by is null then null else coalesce(
           (select case when count(distinct c.keys) = 1 then min(c.keys) end from classes c where c.id = any (f.session_ids)),
           array['not_allocated']) end
    from facts f
$function$
