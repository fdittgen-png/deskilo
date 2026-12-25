-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_sale_scope(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone, p_by text, p_filter_by text DEFAULT NULL::text, p_filter_value text DEFAULT NULL::text)
 RETURNS TABLE(measure text, ref uuid, at timestamp with time zone, kind text, amount_minor bigint, currency text, session_ids uuid[], number text, open boolean, sale uuid, own boolean, keys text[])
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with named as materialized (
    select distinct k.key
      from public.session_kpi_scope(p_workspace_id, p_from, p_to, nullif(p_filter_by, 'practitioner'),
                                    case when p_filter_by <> 'practitioner' then p_filter_value end) s
     cross join unnest(s.teacher_keys) k(key) where 'practitioner' in (p_by, p_filter_by)
  ), facts as materialized (
    select x.*, row_number() over () as n from public.session_sale_facts(p_workspace_id, p_from, p_to) x
  ), classes as materialized (
    select s.id, t.keys as teachers, public.session_class_key(p_by, s.service_id, s.room_id, l.at) as cut_key,
           public.session_class_key(p_filter_by, s.service_id, s.room_id, l.at) as filter_key
      from public.sessions s join public.workspaces w on w.id = s.workspace_id
      cross join lateral (select s.starts_at at time zone coalesce(nullif(w.timezone, ''), 'UTC') as at) l
      cross join lateral (select coalesce(array_agg(distinct coalesce(n.key, 'others')), array['none']) as keys
                            from public.session_given_by(s.id) g left join named n on n.key = g.practitioner_id::text
                           where 'practitioner' in (p_by, p_filter_by)) t
     where (p_by is not null or p_filter_by is not null)
       and s.workspace_id = p_workspace_id and s.id in (select unnest(f.session_ids) from facts f)
  ), keys as (
    select f.n, case when count(distinct c.teachers) = 1 then min(c.teachers) end as teachers,
           case when count(distinct c.cut_key) = 1 then min(c.cut_key) end as cut_key,
           case when count(distinct c.filter_key) = 1 then min(c.filter_key) end as filter_key
      from facts f cross join unnest(f.session_ids) i(id) join classes c on c.id = i.id group by f.n
  ), keyed as (
    select f.*, coalesce(k.teachers, array['not_allocated']) as teachers, coalesce(k.cut_key, 'not_allocated') as cut_key,
           coalesce(k.filter_key, 'not_allocated') as filter_key
      from facts f left join keys k on k.n = f.n
  )
  select k.measure, k.ref, k.at, k.kind, k.amount_minor, k.currency, k.session_ids, k.number, k.open, k.sale, k.own,
         case when p_by = 'practitioner' then k.teachers when p_by is not null then array[k.cut_key] end
    from keyed k
   where p_filter_by is null
      or case when p_filter_by = 'practitioner' then p_filter_value = any (k.teachers) else p_filter_value = k.filter_key end
$function$
