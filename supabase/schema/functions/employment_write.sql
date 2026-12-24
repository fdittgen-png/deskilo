-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.employment_write(p_term employment_terms)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_revision integer := public.employment_revision(p_term.member_id) + 1;
begin
  if p_term.state = 'stated' and exists (
       select 1 from public.employment_current(p_term.member_id) t
        where t.term_id <> p_term.term_id
          and daterange(t.valid_from, t.valid_until, '[)') && daterange(p_term.valid_from, p_term.valid_until, '[)')) then
    raise exception 'these terms overlap others of the same person' using errcode = 'DKO01', detail = 'employment_overlap';
  end if;
  insert into public.employment_terms (workspace_id, member_id, revision, term_id, state, valid_from, valid_until,
                                       monthly_amount_minor, currency_code, pay_basis, due_day, employee_number, cause, changed_by)
  values (p_term.workspace_id, p_term.member_id, v_revision, p_term.term_id, p_term.state, p_term.valid_from, p_term.valid_until,
          p_term.monthly_amount_minor, p_term.currency_code, p_term.pay_basis, p_term.due_day, p_term.employee_number,
          p_term.cause, p_term.changed_by);
  return v_revision;
end;
$function$
