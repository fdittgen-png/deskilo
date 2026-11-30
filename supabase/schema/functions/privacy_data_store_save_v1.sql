-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.privacy_data_store_save_v1(p_workspace_id uuid, p_request_id uuid, p_store jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text;
  v_done jsonb;
  v_row public.privacy_data_stores;
  v_name text;
  v_purpose text;
  v_policy uuid;
begin
  perform public.command_actor(p_workspace_id, 'workspaceSettings', 'privacyRecords', 'not allowed to keep the privacy records', 'the privacy records are off');
  if p_store is null or jsonb_typeof(p_store) <> 'object' then
    raise exception 'a data store is an object' using errcode = 'DKX06', detail = 'failed';
  end if;
  v_digest := md5(p_workspace_id::text || '|' || p_store::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'privacy_data_store_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  v_name := btrim(coalesce(p_store ->> 'name', ''));
  v_purpose := btrim(coalesce(p_store ->> 'purpose', ''));
  v_policy := nullif(p_store ->> 'retention_policy_id', '')::uuid;
  if char_length(v_name) not between 1 and 120 then
    raise exception 'a data store is named in 1 to 120 characters' using errcode = 'DKX06', detail = 'name';
  end if;
  if char_length(v_purpose) not between 1 and 500 then
    raise exception 'a data store names its purpose in 1 to 500 characters' using errcode = 'DKX06', detail = 'text';
  end if;
  if nullif(p_store ->> 'id', '') is not null then
    select * into v_row from public.privacy_data_stores
     where id = (p_store ->> 'id')::uuid and workspace_id = p_workspace_id for update;
    if v_row.id is null then
      raise exception 'no such data store of the business' using errcode = 'DKX06', detail = 'record_unknown';
    end if;
  end if;
  -- a store keeps the policy it already names, retired since or not; a policy it newly names is an active one of the business
  if v_policy is not null and v_policy is distinct from v_row.retention_policy_id then
    perform public.retention_policy_active(p_workspace_id, v_policy);
  end if;
  if exists (select 1 from public.privacy_data_stores x
              where x.workspace_id = p_workspace_id and x.retired_at is null and x.id is distinct from v_row.id
                and lower(x.name) = lower(v_name)) then
    raise exception 'another active data store has this name' using errcode = 'DKX06', detail = 'name';
  end if;
  if v_row.id is null then
    insert into public.privacy_data_stores (workspace_id, name, purpose, retention_policy_id)
    values (p_workspace_id, v_name, v_purpose, v_policy) returning * into v_row;
  else
    update public.privacy_data_stores set name = v_name, purpose = v_purpose, retention_policy_id = v_policy
     where id = v_row.id returning * into v_row;
  end if;
  return public.request_finish(p_workspace_id, p_request_id, 'privacy_data_store_save', v_digest,
    jsonb_build_object('id', v_row.id, 'name', v_row.name, 'purpose', v_row.purpose,
                       'retention_policy_id', v_row.retention_policy_id, 'retired', v_row.retired_at is not null));
end;
$function$
