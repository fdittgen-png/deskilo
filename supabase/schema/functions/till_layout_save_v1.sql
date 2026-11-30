-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_layout_save_v1(p_workspace_id uuid, p_request_id uuid, p_till_id uuid, p_name text, p_expected_version integer, p_layout jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row public.till_layouts%rowtype;
  v_problems text[];
  v_digest text := md5(concat_ws('|', p_till_id, p_name, p_expected_version, p_layout::text));
  v_done jsonb;
begin
  perform public.command_actor(p_workspace_id, 'configureTill', 'counterTillLayout', 'not allowed to lay out the tills',
    'till layouts are off in this business', 'DKG01');
  v_done := public.request_begin(p_workspace_id, p_request_id, 'till_layout_save', v_digest);
  if v_done is not null then
    return v_done || '{"replayed": true}'::jsonb;
  end if;
  if not exists (select 1 from public.counter_tills t where t.id = p_till_id and t.workspace_id = p_workspace_id) then
    raise exception 'no such till in this business' using errcode = 'DKL02', detail = '{"reason": "till"}';
  end if;
  -- one editor at a time per till: the second waits here and then meets the version the first wrote
  perform pg_advisory_xact_lock(hashtextextended('till_layout:' || p_till_id::text, 0));
  select * into v_row from public.till_layouts where till_id = p_till_id and status = 'draft';
  if coalesce(v_row.version, 0) <> coalesce(p_expected_version, 0) then
    raise exception 'someone changed this layout: reload it' using errcode = 'DKL10', detail = '{"reason": "version"}';
  end if;
  v_problems := public.till_layout_problems(p_workspace_id, p_name, p_layout,
    coalesce((public.setting_value(p_workspace_id, 'counter.layout_max_cells') #>> '{}')::integer, 200));
  if cardinality(v_problems) > 0 then
    raise exception 'this layout cannot be saved' using errcode = 'DKL02', detail = jsonb_build_object('reason', v_problems[1])::text;
  end if;
  if v_row.id is null then
    insert into public.till_layouts (workspace_id, till_id, name, version, status, layout)
    values (p_workspace_id, p_till_id, btrim(p_name), 1, 'draft', p_layout)
    returning * into v_row;
  else
    update public.till_layouts set name = btrim(p_name), layout = p_layout, version = version + 1
     where id = v_row.id returning * into v_row;
  end if;
  return public.request_finish(p_workspace_id, p_request_id, 'till_layout_save', v_digest,
    jsonb_build_object('id', v_row.id, 'version', v_row.version)) || '{"replayed": false}'::jsonb;
end
$function$
