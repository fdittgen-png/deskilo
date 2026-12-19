-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.client_consents_of_v1(p_workspace_id uuid, p_member_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.client_record_reader(p_workspace_id);
  v_path text;
  v_list jsonb;
begin
  if public.mcp_is_delegated() or v_me is null or not public.feature_effective(p_workspace_id, 'clientRecords')
     or not exists (select 1 from public.client_record_customer(p_workspace_id, p_member_id)) then
    perform public.client_record_closed();
  end if;
  v_path := case when v_me = p_member_id then 'subject'
                 when public.has_permission(p_workspace_id, 'recordClientConsent') then 'consent_staff'
                 else public.client_record_access(p_workspace_id, p_member_id, 'operational', null) end;
  if v_path is null then
    perform public.client_record_closed();
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'purpose', c.purpose, 'document_version', c.document_version,
                                               'version', c.version, 'decision', c.decision, 'source', c.source,
                                               'evidence', c.evidence, 'effective_at', c.effective_at,
                                               'recorded_by_member_id', c.recorded_by_member_id)
                            order by c.purpose, c.version), '[]'::jsonb)
    into v_list
    from public.client_record_consents c where c.workspace_id = p_workspace_id and c.member_id = p_member_id;
  insert into public.client_record_reads (workspace_id, member_id, read_kind, reader_member_id, reach)
  values (p_workspace_id, p_member_id, 'consents', v_me, v_path);
  return v_list;
end;
$function$
