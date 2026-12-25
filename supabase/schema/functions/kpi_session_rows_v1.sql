-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_session_rows_v1(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone, p_filter_by text DEFAULT NULL::text, p_filter_value text DEFAULT NULL::text, p_after_starts timestamp with time zone DEFAULT NULL::timestamp with time zone, p_after_id uuid DEFAULT NULL::uuid, p_limit integer DEFAULT 100)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_limit int := least(greatest(coalesce(p_limit, 100), 1), 200);
  v_people boolean;
  v_fees boolean;
  v_rows jsonb;
  v_next jsonb;
begin
  perform public.require_session_figures(p_workspace_id, p_from, p_to, null, p_filter_by, p_filter_value);
  if (p_after_starts is null) <> (p_after_id is null) then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'a page goes on after a start and an id');
  end if;
  if public.session_kpi_withheld(p_workspace_id, p_from, p_to, p_filter_by, p_filter_value) then
    return '{"rows": [], "next": null, "withheld": true}'::jsonb;
  end if;
  v_people := coalesce(public.has_permission(p_workspace_id, 'viewPersonalData'), false);
  -- a fee may be a share of what the class was worth: where that is withheld, the fee is too
  v_fees := v_people and public.session_fee_readable(p_workspace_id)
            and not public.session_sale_withheld(p_workspace_id, p_from, p_to, p_filter_by, p_filter_value);
  with page as (
    select s.*, row_number() over (order by s.starts_at, s.session_id) as n
      from public.session_kpi_scope(p_workspace_id, p_from, p_to, p_filter_by, p_filter_value) s
     where p_after_starts is null or (s.starts_at, s.session_id) > (p_after_starts, p_after_id)
     order by s.starts_at, s.session_id limit v_limit + 1
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'session_id', p.session_id, 'starts_at', p.starts_at, 'ends_at', p.ends_at,
           'service_id', p.service_id, 'service', coalesce(v.name, ''), 'room_id', p.room_id, 'room', coalesce(r.name, ''),
           'offered', p.offered, 'taken', p.taken, 'came', p.came, 'not_come', p.not_come, 'attendance_open', p.attendance_open,
           'late_cancellations', p.late_not_refilled, 'waiting', p.waiting)
           || case when v_people then jsonb_build_object(
                'teachers', (select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'name', t.display_name) order by o.n), '[]'::jsonb)
                               from unnest(p.teachers) with ordinality o(id, n)
                               join public.session_practitioners t on t.workspace_id = p_workspace_id and t.id = o.id
                              where t.id::text = any (p.teacher_keys)),
                'teachers_withheld', 'others' = any (p.teacher_keys)) else '{}'::jsonb end
           || case when v_fees and not 'others' = any (p.teacher_keys)
                then jsonb_strip_nulls(jsonb_build_object('fee', public.session_fee_of_class(p.session_id))) else '{}'::jsonb end
           order by p.n) filter (where p.n <= v_limit), '[]'::jsonb),
         case when count(*) > v_limit then
           (jsonb_agg(jsonb_build_object('starts_at', p.starts_at, 'id', p.session_id)) filter (where p.n = v_limit)) -> 0 end
    into v_rows, v_next
    from page p
    left join public.services v on v.workspace_id = p_workspace_id and v.id = p.service_id
    left join public.session_rooms r on r.workspace_id = p_workspace_id and r.id = p.room_id;
  return jsonb_build_object('rows', v_rows, 'next', v_next, 'withheld', false);
end
$function$
