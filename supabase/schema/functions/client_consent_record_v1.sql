-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.client_consent_record_v1(p_workspace_id uuid, p_request_id uuid, p_member_id uuid, p_purpose text, p_document_version text, p_decision text, p_expected_version integer, p_evidence text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.client_record_reader(p_workspace_id);
  v_source text;
  v_digest text := md5(jsonb_build_array(p_member_id, btrim(coalesce(p_purpose, '')), btrim(coalesce(p_document_version, '')),
                                         p_decision, p_expected_version, p_evidence)::text);
  v_done jsonb;
  v_last public.client_record_consents;
  v_id uuid;
begin
  if public.mcp_is_delegated() or v_me is null or not public.feature_effective(p_workspace_id, 'clientRecords')
     or not exists (select 1 from public.client_record_customer(p_workspace_id, p_member_id)) then
    perform public.client_record_closed();
  end if;
  if v_me = p_member_id then
    v_source := 'subject';
  else
    perform public.command_actor(p_workspace_id, 'recordClientConsent', 'clientRecords',
                                 'this page is closed to you', 'this page is closed to you');
    v_source := 'staff';
  end if;
  v_done := public.request_begin(p_workspace_id, p_request_id, 'client_consent_record', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if char_length(btrim(coalesce(p_purpose, ''))) not between 1 and 200
     or char_length(btrim(coalesce(p_document_version, ''))) not between 1 and 100 then
    raise exception 'a consent names its purpose and the version of its document' using errcode = 'DKO01',
      detail = 'consent_terms';
  end if;
  if p_decision is null or p_decision not in ('given', 'refused', 'withdrawn') then
    raise exception 'a consent is given, refused or withdrawn' using errcode = 'DKO01', detail = 'decision';
  end if;
  if (v_source = 'staff') <> (char_length(btrim(coalesce(p_evidence, ''))) between 1 and 500) then
    raise exception 'a consent recorded for the customer says where they gave it' using errcode = 'DKO01',
      detail = 'evidence';
  end if;
  select * into v_last from public.client_record_consents c
   where c.workspace_id = p_workspace_id and c.member_id = p_member_id and c.purpose = btrim(p_purpose)
   order by c.version desc limit 1;
  if coalesce(v_last.version, 0) <> coalesce(p_expected_version, -1) then
    raise exception 'the consent changed since it was read' using errcode = 'DKO05', detail = 'consent_changed';
  end if;
  if p_decision = 'withdrawn'
     and (v_last.decision is distinct from 'given' or v_last.document_version <> btrim(p_document_version)) then
    raise exception 'only a consent given is withdrawn' using errcode = 'DKO01', detail = 'nothing_to_withdraw';
  end if;
  begin
    insert into public.client_record_consents (workspace_id, member_id, purpose, document_version, version, decision,
                                               source, evidence, recorded_by_member_id)
    values (p_workspace_id, p_member_id, btrim(p_purpose), btrim(p_document_version), coalesce(v_last.version, 0) + 1,
            p_decision, v_source, case when v_source = 'staff' then btrim(p_evidence) end, v_me)
    returning id into v_id;
  exception when unique_violation then
    raise exception 'the consent changed since it was read' using errcode = 'DKO05', detail = 'consent_changed';
  end;
  return public.request_finish(p_workspace_id, p_request_id, 'client_consent_record', v_digest,
                               jsonb_build_object('id', v_id, 'version', coalesce(v_last.version, 0) + 1, 'source', v_source));
end;
$function$
