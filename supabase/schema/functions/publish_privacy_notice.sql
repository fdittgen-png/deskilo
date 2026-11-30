-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.publish_privacy_notice(p_workspace_id uuid, p_version text, p_manifest jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row public.privacy_notices;
begin
  if p_workspace_id is null then
    if not public.is_instance_operator() then
      raise exception 'only the operator of this installation publishes its privacy notice' using errcode = 'DKN01', detail = 'not_operator';
    end if;
  elsif auth.uid() is null or not public.is_owner_of(p_workspace_id) then
    raise exception 'only the owner publishes the privacy notice of a space' using errcode = 'DKN01', detail = 'not_owner';
  end if;
  if p_version is null or p_version !~ '^[0-9A-Za-z._-]{1,40}$' then
    raise exception 'a notice version is 1 to 40 letters, digits, dots, dashes or underscores' using errcode = 'DKX06', detail = 'notice_version';
  end if;
  if not public.privacy_notice_manifest_valid(p_manifest) then
    raise exception 'a notice names its controller, rights contact, retention and, per recipient, role, purpose, legal basis, data categories, region, transfer mechanism and whether it is essential — and holds no credential' using errcode = 'DKX06', detail = 'notice_manifest';
  end if;
  if p_manifest ? 'retention_policy_id' then
    if p_workspace_id is null then
      raise exception 'the installation''s notice names its retention in words' using errcode = 'DKX06', detail = 'policy';
    end if;
    perform public.retention_policy_active(p_workspace_id, (p_manifest ->> 'retention_policy_id')::uuid);
  end if;
  if exists (select 1 from public.privacy_notices n
              where n.space_id is not distinct from p_workspace_id
                and n.version = p_version) then
    perform public.refuse('DKX06', '{"reason": "notice_version_taken"}'::jsonb, 'that version was already published; publish a new one');
  end if;
  update public.privacy_notices n set status = 'superseded'
   where n.space_id is not distinct from p_workspace_id and n.status = 'published';
  insert into public.privacy_notices (space_id, version, manifest, published_by)
  values (p_workspace_id, p_version, p_manifest - 'seeded', auth.uid())
  returning * into v_row;
  return to_jsonb(v_row) - 'published_by';
end $function$
