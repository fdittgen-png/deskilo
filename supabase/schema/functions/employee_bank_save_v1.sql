-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.employee_bank_save_v1(p_workspace_id uuid, p_request_id uuid, p_member_id uuid, p_follows integer, p_account_holder text, p_iban text, p_bic text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.employment_writer(p_workspace_id, p_member_id);
  v_holder text := btrim(coalesce(p_account_holder, ''));
  v_iban text := upper(regexp_replace(coalesce(p_iban, ''), '\s', '', 'g'));
  v_bic text := upper(regexp_replace(coalesce(p_bic, ''), '\s', '', 'g'));
  v_digest text := md5(jsonb_build_array(p_member_id, p_follows, v_holder, v_iban, v_bic)::text);
  v_done jsonb := public.request_begin(p_workspace_id, p_request_id, 'employee_bank_save', v_digest);
  v_check text := public.supplier_iban_check(v_iban);
  v_last public.employee_bank_revisions;
  v_validation text := 'invalid';
  v_detail text := '';
begin
  if v_done is not null then
    return v_done;
  end if;
  perform 1 from public.members m where m.workspace_id = p_workspace_id and m.id = p_member_id for update;
  v_me := public.employment_writer(p_workspace_id, p_member_id);
  -- in a statement after the lock, which sees the erasure it waited for
  if exists (select 1 from public.members m join public.client_record_disposals d on d.workspace_id = m.workspace_id and d.member_id = m.id
              where m.workspace_id = p_workspace_id and m.id = p_member_id and m.status = 'exited'
                and d.record_id is null and d.cause = 'membership_erasure') then
    raise exception 'this person erased their membership' using errcode = 'DKO01', detail = 'account_erased';
  end if;
  select * into v_last from public.employee_bank_revisions b where b.member_id = p_member_id order by b.revision desc limit 1;
  if p_follows is distinct from coalesce(v_last.revision, 0) then
    raise exception 'the bank account changed since it was read' using errcode = 'DKO05', detail = 'account_changed';
  end if;
  if char_length(v_holder) > 200 or char_length(v_iban) > 40 or char_length(v_bic) > 20 then
    raise exception 'the holder, the IBAN or the BIC is too long' using errcode = 'DKO01', detail = 'account_details';
  end if;
  if v_holder = '' and v_iban = '' and v_bic = '' then
    v_validation := 'cleared';
  elsif v_check <> 'valid' then
    v_detail := 'iban_' || v_check;
  elsif v_bic <> '' and v_bic !~ '^[A-Z]{6}[A-Z0-9]{2}([A-Z0-9]{3})?$' then
    v_detail := 'bic_format';
  else
    v_validation := 'valid';
  end if;
  -- the same account again, or none where there was none, is no new revision
  if (v_holder, v_iban, v_bic) is distinct from (coalesce(v_last.account_holder, ''), coalesce(v_last.iban, ''), coalesce(v_last.bic, '')) then
    insert into public.employee_bank_revisions (workspace_id, member_id, revision, account_holder, iban, bic, validation,
                                                validation_detail, changed_by)
    values (p_workspace_id, p_member_id, p_follows + 1, v_holder, v_iban, v_bic, v_validation, v_detail, v_me)
    returning * into v_last;
  end if;
  return public.request_finish(p_workspace_id, p_request_id, 'employee_bank_save', v_digest,
    jsonb_build_object('subject_id', p_member_id, 'account_revision', coalesce(v_last.revision, 0),
                       'validation', coalesce(v_last.validation, 'cleared'), 'validation_detail', coalesce(v_last.validation_detail, '')));
end;
$function$
