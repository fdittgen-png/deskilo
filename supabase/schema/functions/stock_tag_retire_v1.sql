-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_tag_retire_v1(p_workspace_id uuid, p_request_id uuid, p_code text, p_reason text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_code text := public.stock_tag_normalize(p_code);
  v_digest text;
  v_done jsonb;
  t public.stock_tags;
  v_result jsonb;
begin
  v_me := public.stock_tag_actor(p_workspace_id);
  if p_request_id is null or v_code is null or char_length(coalesce(p_reason, '')) > 200 then
    perform public.stock_config_refuse('code', 'tag_malformed');
  end if;
  v_digest := md5(jsonb_build_array(v_code, coalesce(p_reason, ''))::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'stock_tag_retire', v_digest);
  if v_done is not null then return v_done; end if;
  perform pg_advisory_xact_lock(hashtextextended('stock_tag:' || p_workspace_id::text || ':' || v_code, 0));
  select * into t from public.stock_tags where workspace_id = p_workspace_id and code = v_code and state = 'active' for update;
  if t.id is null then
    raise exception 'not a tag in force in this business' using errcode = 'DKG04';
  end if;
  if t.owner_kind = 'piece' then
    if exists (select 1 from public.stock_tagged_units u where u.id = t.piece_id and u.state = 'in_stock') then
      raise exception 'this piece is in stock: move it out or write it off first' using errcode = 'DKG24';
    end if;
    update public.stock_tagged_units set state = 'retired' where id = t.piece_id;
  end if;
  update public.stock_tags set state = 'retired', retired_at = public.business_now(p_workspace_id), retired_reason = coalesce(p_reason, ''), retired_by_member_id = v_me
   where id = t.id;
  v_result := jsonb_build_object('tag_id', t.id, 'code', v_code, 'retired', true);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'stock_tag_retire', v_digest, v_result);
end;
$function$
