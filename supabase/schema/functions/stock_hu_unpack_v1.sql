-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_hu_unpack_v1(p_workspace_id uuid, p_request_id uuid, p_unit_id uuid, p_revision integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.stock_ops_actor(p_workspace_id);
  v_digest text;
  v_done jsonb;
  v_u public.stock_handling_units;
begin
  perform public.stock_hu_require(p_workspace_id);
  if p_request_id is null then
    perform public.refuse('DKG07', null, 'an unpack has a request id');
  end if;
  v_digest := md5('hu_unpack|' || p_unit_id::text || '|' || coalesce(p_revision::text, ''));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'stock_hu_unpack', v_digest);
  if v_done is not null then return v_done; end if;
  v_u := public.stock_hu_lock(p_workspace_id, p_unit_id, p_revision);
  update public.stock_handling_units set parent_unit_id = null, revision = revision + 1
   where workspace_id = p_workspace_id and parent_unit_id = v_u.id;
  delete from public.stock_handling_unit_lines where workspace_id = p_workspace_id and unit_id = v_u.id;
  update public.stock_handling_units set state = 'unpacked', revision = revision + 1 where id = v_u.id;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'stock_hu_unpack', v_digest,
    jsonb_build_object('request_id', p_request_id, 'unit', public.stock_hu_json(p_workspace_id, v_u.id)));
end;
$function$
