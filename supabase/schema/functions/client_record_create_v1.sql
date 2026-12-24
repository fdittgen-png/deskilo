-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.client_record_create_v1(p_workspace_id uuid, p_request_id uuid, p_member_id uuid, p_purpose text, p_category text, p_retention_policy_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.command_actor(p_workspace_id, 'writeClientRecords', 'clientRecords',
                                    'this page is closed to you', 'this page is closed to you');
  v_digest text := md5(jsonb_build_array(p_member_id, btrim(coalesce(p_purpose, '')), p_category, p_retention_policy_id)::text);
  v_done jsonb;
  v_policy public.retention_policies;
  v_id uuid;
begin
  if p_category is null or p_category not in ('operational', 'sensitive') then
    raise exception 'a record is operational or sensitive' using errcode = 'DKO01', detail = 'category';
  end if;
  perform 1 from public.members c where c.workspace_id = p_workspace_id and c.id = p_member_id for share;
  -- in a statement after the lock, which sees the erasure it waited for; who left without erasing is no such client
  if exists (select 1 from public.members c join public.client_record_disposals d on d.workspace_id = c.workspace_id and d.member_id = c.id
              where c.workspace_id = p_workspace_id and c.id = p_member_id and c.status = 'exited'
                and d.record_id is null and d.cause = 'membership_erasure')
     or public.client_record_access(p_workspace_id, p_member_id, p_category, null) is null then
    perform public.client_record_closed();
  end if;
  v_done := public.request_begin(p_workspace_id, p_request_id, 'client_record_create', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if char_length(btrim(coalesce(p_purpose, ''))) not between 1 and 200 then
    raise exception 'a record names its purpose in 1 to 200 characters' using errcode = 'DKO01', detail = 'purpose';
  end if;
  v_policy := public.client_record_policy(p_workspace_id, p_retention_policy_id, p_category);
  insert into public.client_records (workspace_id, member_id, purpose, category, retention_policy_id,
                                     retention_policy_version, author_member_id)
  values (p_workspace_id, p_member_id, btrim(p_purpose), p_category, v_policy.id, v_policy.version, v_me)
  returning id into v_id;
  return public.request_finish(p_workspace_id, p_request_id, 'client_record_create', v_digest,
                               jsonb_build_object('id', v_id, 'revision', 1));
end;
$function$
