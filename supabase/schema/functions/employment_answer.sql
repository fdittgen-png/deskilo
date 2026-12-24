-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.employment_answer(p_workspace_id uuid, p_member uuid, p_terms boolean, p_account boolean, p_history boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_today date := public.workspace_today(p_workspace_id);
  v_last public.employee_bank_revisions;
  v jsonb;
begin
  select * into v_last from public.employee_bank_revisions b where b.member_id = p_member order by b.revision desc limit 1;
  v := jsonb_build_object('member_id', p_member, 'account_given', coalesce(v_last.validation <> 'cleared', false));
  if p_terms then
    v := v || jsonb_build_object('revision', public.employment_revision(p_member), 'employed', public.employment_on(p_member, v_today),
      'terms', coalesce((select jsonb_agg(jsonb_build_object('term_id', t.term_id, 'revision', t.revision,
          'valid_from', t.valid_from, 'valid_until', t.valid_until, 'monthly_amount_minor', t.monthly_amount_minor,
          'currency_code', t.currency_code, 'pay_basis', t.pay_basis, 'due_day', t.due_day, 'employee_number', t.employee_number,
          'standing', case when t.valid_from > v_today then 'coming' when t.valid_until <= v_today then 'past' else 'in_force' end)
          order by t.valid_from nulls first) from public.employment_current(p_member) t), '[]'::jsonb));
    if p_history then
      v := v || jsonb_build_object('history', coalesce((select jsonb_agg(jsonb_build_object('term_id', t.term_id, 'revision', t.revision,
          'state', t.state, 'valid_from', t.valid_from, 'valid_until', t.valid_until, 'monthly_amount_minor', t.monthly_amount_minor,
          'currency_code', t.currency_code, 'pay_basis', t.pay_basis, 'due_day', t.due_day, 'employee_number', t.employee_number,
          'cause', t.cause, 'changed_by', t.changed_by, 'changed_at', t.changed_at) order by t.revision desc)
          from public.employment_terms t where t.member_id = p_member), '[]'::jsonb));
    end if;
  end if;
  if p_account then
    v := v || jsonb_build_object('account_revision', coalesce(v_last.revision, 0), 'account', case when v_last.validation <> 'cleared' then
      jsonb_build_object('account_holder', v_last.account_holder, 'iban', v_last.iban, 'bic', v_last.bic,
                         'validation', v_last.validation, 'validation_detail', v_last.validation_detail) end);
    if p_history then
      v := v || jsonb_build_object('account_history', coalesce((select jsonb_agg(jsonb_build_object('revision', b.revision,
          'account_holder', b.account_holder, 'iban', b.iban, 'bic', b.bic, 'validation', b.validation,
          'validation_detail', b.validation_detail, 'changed_by', b.changed_by, 'changed_at', b.changed_at) order by b.revision desc)
          from public.employee_bank_revisions b where b.member_id = p_member), '[]'::jsonb));
    end if;
  end if;
  return v;
end;
$function$
