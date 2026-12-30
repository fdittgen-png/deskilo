-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_sessions(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone, p_cut text DEFAULT NULL::text, p_filter_by text DEFAULT NULL::text, p_filter_value text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_withheld boolean;
  v_answer jsonb; v_whole jsonb; v_parts jsonb; v_others jsonb;
  v_open bigint; v_overlap boolean;
  v_quality text[] := '{}'; v_reasons text[] := '{}';
begin
  perform public.require_session_figures(p_workspace_id, p_from, p_to, p_cut, p_filter_by, p_filter_value);
  v_answer := jsonb_build_object(
    'kpi', 'sessions.held', 'version', 1, 'from', p_from, 'to', p_to,
    'timezone', (select coalesce(nullif(w.timezone, ''), 'UTC') from public.workspaces w where w.id = p_workspace_id),
    'cut', p_cut, 'filter_by', p_filter_by, 'filter_value', p_filter_value, 'computed_at', public.business_now(p_workspace_id));
  v_withheld := public.session_kpi_withheld(p_workspace_id, p_from, p_to, p_filter_by, p_filter_value);
  if v_withheld then
    return v_answer || '{"sessions": null, "figures": {}, "parts": [], "others": null, "parts_overlap": false,
                         "quality": ["unavailable"], "reasons": ["group_too_small"]}'::jsonb;
  end if;
  with s as materialized (
    select x.*, x.came + x.not_come > 0 or x.attendance_open = 0 as marked
      from public.session_kpi_scope(p_workspace_id, p_from, p_to, p_filter_by, p_filter_value) x
  ), placed as (
    select k.key, s.* from s cross join lateral unnest(
      case p_cut when 'service' then array[s.service_id::text]
                 when 'room' then array[coalesce(s.room_id::text, 'none')]
                 when 'weekday' then array[s.weekday::text]
                 when 'hour' then array[s.hour::text]
                 when 'practitioner' then s.teacher_keys end) k(key)
  ), parts as (
    select p.key,
           case p_cut when 'service' then (select v.name from public.services v where v.workspace_id = p_workspace_id and v.id::text = p.key)
                      when 'room' then (select r.name from public.session_rooms r where r.workspace_id = p_workspace_id and r.id::text = p.key)
                      when 'practitioner' then (select t.display_name from public.session_practitioners t where t.workspace_id = p_workspace_id and t.id::text = p.key)
           end as name,
           public.session_kpi_figures(count(*), sum(p.offered), sum(p.taken), sum(p.came), sum(p.not_come),
                                      count(*) filter (where p.marked), sum(p.late_not_refilled), sum(p.waiting)) as figures
      from placed p group by p.key
  )
  select (select public.session_kpi_figures(count(*), sum(s.offered), sum(s.taken), sum(s.came), sum(s.not_come),
                                            count(*) filter (where s.marked), sum(s.late_not_refilled), sum(s.waiting)) from s),
         (select coalesce(sum(s.attendance_open), 0) from s),
         (select coalesce(jsonb_agg(jsonb_build_object('key', q.key, 'name', coalesce(q.name, '')) || q.figures
                                    order by case when p_cut in ('weekday', 'hour') then q.key::int end, q.name nulls last, q.key), '[]'::jsonb)
            from parts q where q.key <> 'others'),
         (select q.figures from parts q where q.key = 'others'),
         p_cut is not distinct from 'practitioner' and exists (select 1 from s where cardinality(s.teacher_keys) > 1)
    into v_whole, v_open, v_parts, v_others, v_overlap;
  if (v_whole ->> 'sessions')::int = 0 then
    v_quality := v_quality || 'not_applicable'::text;
    v_reasons := v_reasons || 'nothing_offered'::text;
  end if;
  if v_open > 0 then
    v_quality := v_quality || 'partial'::text;
    v_reasons := v_reasons || 'attendance_open'::text;
  end if;
  if p_to > public.business_now(p_workspace_id) then
    v_quality := case when 'partial' = any (v_quality) then v_quality else v_quality || 'partial'::text end;
    v_reasons := v_reasons || 'period_not_over'::text;
  end if;
  if v_others is not null then
    v_reasons := v_reasons || 'group_too_small'::text;
    -- everybody stands among the others: then "others" would be one small group under another name
    if not exists (select 1 from jsonb_array_elements(v_parts) p where p ->> 'key' <> 'none') then
      v_others := null;
    end if;
  end if;
  return v_answer || v_whole || jsonb_build_object('parts', v_parts, 'others', v_others, 'parts_overlap', v_overlap,
    'quality', to_jsonb(v_quality), 'reasons', to_jsonb(v_reasons));
end
$function$
