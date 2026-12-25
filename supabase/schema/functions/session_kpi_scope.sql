-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_kpi_scope(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone, p_filter_by text, p_filter_value text)
 RETURNS TABLE(session_id uuid, service_id uuid, room_id uuid, starts_at timestamp with time zone, ends_at timestamp with time zone, weekday integer, hour integer, teachers uuid[], teacher_keys text[], offered integer, taken integer, came integer, not_come integer, attendance_open integer, late_not_refilled integer, waiting integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with f as materialized (
    -- the classes the question is about come first: the customers of a teacher are counted among them
    select x.* from public.session_kpi_facts(p_workspace_id, p_from, p_to) x
     where p_filter_by is null or p_filter_by = 'practitioner'
        or p_filter_value = case p_filter_by when 'service' then x.service_id::text
                                             when 'room' then coalesce(x.room_id::text, 'none')
                                             when 'weekday' then x.weekday::text
                                             when 'hour' then x.hour::text end
  ), rule as (
    select (public.kpi_registry() #>> '{sessions.fill_rate,min_cohort}')::int as smallest
  ), customers as (
    select t.id as teacher, p.id as person from f cross join unnest(f.teachers) t(id) left join lateral unnest(f.people) p(id) on true
  ), ranked as (
    select c.teacher, count(distinct c.person) as people, row_number() over (order by count(distinct c.person), c.teacher) as n
      from customers c group by c.teacher
  ), few as (
    select count(*) filter (where r.people < rule.smallest) as n, count(*) as teachers from rule left join ranked r on true
  ), together as (
    -- how many of the smallest stand as "others": none, or at least two with enough customers between them, or everybody
    select case when few.n = 0 then 0 else coalesce((
             select min(r.n) from ranked r where r.n >= few.n
                and (select count(distinct c.person) from customers c join ranked q on q.teacher = c.teacher where q.n <= r.n) >= rule.smallest),
             few.teachers) end as n
      from few cross join rule
  ), named as (
    select f.*, coalesce((select array_agg(distinct case when r.n > together.n then r.teacher::text else 'others' end)
                            from ranked r cross join together where r.teacher = any (f.teachers)), array['none']) as teacher_keys
      from f
  )
  select n.session_id, n.service_id, n.room_id, n.starts_at, n.ends_at, n.weekday, n.hour, n.teachers, n.teacher_keys,
         n.offered, n.taken, n.came, n.not_come, n.attendance_open, n.late_not_refilled, n.waiting
    from named n
   where p_filter_by is distinct from 'practitioner' or p_filter_value = any (n.teacher_keys)
$function$
