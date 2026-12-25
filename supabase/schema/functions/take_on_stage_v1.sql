-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_stage_v1(p_workspace uuid, p_request_id uuid, p_kind text, p_file_name text, p_sha256 text, p_rows jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_hash text := lower(btrim(coalesce(p_sha256, '')));
  v_name text := btrim(coalesce(p_file_name, ''));
  b public.take_on_batches;
begin
  perform public.take_on_guard(p_workspace, p_kind);
  v_done := public.command_request_begin(p_workspace, p_request_id, 'take_on_stage',
    md5(jsonb_build_array(p_kind, v_name, v_hash, p_rows)::text));
  -- the request keeps the file's id alone: its counts have moved on since
  if v_done is not null then
    return public.take_on_answer((v_done ->> 'batch_id')::uuid) || '{"replayed": true}'::jsonb;
  end if;
  if v_hash !~ '^[0-9a-f]{64}$' then
    perform public.refuse('DKG11', '{"field": "sha256", "reason": "malformed"}'::jsonb, 'the fingerprint of the file is a SHA-256 in hex');
  end if;
  if char_length(v_name) not between 1 and 255 then
    perform public.refuse('DKG11', '{"field": "file_name", "reason": "malformed"}'::jsonb, 'the file needs a name of 1 to 255 characters');
  end if;
  perform public.take_on_alone(p_workspace);
  select * into b from public.take_on_batches where workspace_id = p_workspace and kind = p_kind and sha256 = v_hash;
  if b.id is null then
    perform public.take_on_file_guard(p_workspace, p_kind, p_rows);
    insert into public.take_on_batches (workspace_id, kind, file_name, sha256)
    values (p_workspace, p_kind, v_name, v_hash) returning * into b;
    perform public.take_on_rows_store(b, p_rows);
  else
    perform public.take_on_rows_refill(b, p_rows);
  end if;
  perform public.command_request_end(p_workspace, p_request_id, jsonb_build_object('batch_id', b.id));
  return public.take_on_answer(b.id);
end;
$function$
