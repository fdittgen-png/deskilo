-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.client_record_update_v1(p_workspace_id uuid, p_request_id uuid, p_record_id uuid, p_expected_revision integer, p_changes jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  -- whether a policy is named and nothing else asked: the one change an archived record takes, and the one that
  -- whoever administers the records makes without the right to write
  v_policy_only boolean := case when jsonb_typeof(p_changes) = 'object'
                                then p_changes - 'retention_policy_id' = '{}'::jsonb
                                     and nullif(p_changes ->> 'retention_policy_id', '') is not null else false end;
  v_me uuid := public.command_actor(p_workspace_id,
                                    case when v_policy_only and public.has_permission(p_workspace_id, 'administerClientRecords')
                                         then 'administerClientRecords' else 'writeClientRecords' end, 'clientRecords',
                                    'this page is closed to you', 'this page is closed to you');
  v_digest text := md5(jsonb_build_array(p_record_id, p_expected_revision, p_changes)::text);
  v_done jsonb;
  v_r public.client_records;
  v_policy public.retention_policies;
  v_purpose text;
  v_state text;
begin
  select * into v_r from public.client_records r where r.id = p_record_id and r.workspace_id = p_workspace_id for update;
  if v_r.id is null or public.client_record_access(p_workspace_id, v_r.member_id, v_r.category,
                                                    case when v_r.category = 'sensitive' then v_r.author_member_id end) is null then
    perform public.client_record_closed();
  end if;
  v_done := public.request_begin(p_workspace_id, p_request_id, 'client_record_update', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if p_changes is null or jsonb_typeof(p_changes) <> 'object' then
    raise exception 'the changes are an object' using errcode = 'DKO01', detail = 'changes';
  end if;
  if v_r.state = 'active' and v_r.erase_asked_at is null then
    -- the rights are asked again: the lock above may have waited while one was taken away
    if not (v_policy_only and public.has_permission(p_workspace_id, 'administerClientRecords')) then
      perform public.command_actor(p_workspace_id, 'writeClientRecords', 'clientRecords',
                                   'this page is closed to you', 'this page is closed to you');
    end if;
  -- a record a hold keeps after its client's membership was erased goes by the erasure and by no policy. The erasure
  -- locks the record for update, so whoever waited for it above reads the mark: the client's row needs no lock here
  elsif v_r.erase_asked_at is not null or not (v_policy_only and public.has_permission(p_workspace_id, 'administerClientRecords')) then
    raise exception 'an archived record is no longer changed' using errcode = 'DKO01', detail = 'record_archived';
  end if;
  if v_r.revision <> coalesce(p_expected_revision, -1) then
    raise exception 'the record changed since it was read' using errcode = 'DKO05', detail = 'record_changed';
  end if;
  v_purpose := case when p_changes ? 'purpose' then btrim(coalesce(p_changes ->> 'purpose', '')) else v_r.purpose end;
  v_state := case when p_changes ? 'state' then p_changes ->> 'state' else v_r.state end;
  if char_length(v_purpose) not between 1 and 200 then
    raise exception 'a record names its purpose in 1 to 200 characters' using errcode = 'DKO01', detail = 'purpose';
  end if;
  if v_state is null or v_state not in ('active', 'archived') then
    raise exception 'a record is active or archived' using errcode = 'DKO01', detail = 'state';
  end if;
  if p_changes ? 'retention_policy_id' then
    v_policy := public.client_record_policy(p_workspace_id, nullif(p_changes ->> 'retention_policy_id', '')::uuid, v_r.category);
  else
    select * into v_policy from public.retention_policies p where p.id = v_r.retention_policy_id;
  end if;
  update public.client_records
     set purpose = v_purpose, state = v_state, retention_policy_id = v_policy.id,
         retention_policy_version = case when p_changes ? 'retention_policy_id' then v_policy.version
                                         else v_r.retention_policy_version end,
         revision = v_r.revision + 1
   where id = v_r.id;
  return public.request_finish(p_workspace_id, p_request_id, 'client_record_update', v_digest,
                               jsonb_build_object('id', v_r.id, 'revision', v_r.revision + 1));
end;
$function$
