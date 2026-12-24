-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.employment_term_save_v1(p_workspace_id uuid, p_request_id uuid, p_member_id uuid, p_follows integer, p_term_id uuid, p_valid_from date, p_valid_until date DEFAULT NULL::date, p_monthly_amount_minor bigint DEFAULT NULL::bigint, p_currency_code text DEFAULT NULL::text, p_pay_basis text DEFAULT NULL::text, p_due_day integer DEFAULT NULL::integer, p_employee_number text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.employment_writer(p_workspace_id, p_member_id);
  v_digest text := md5(jsonb_build_array(p_member_id, p_follows, p_term_id, p_valid_from, p_valid_until, p_monthly_amount_minor,
                                         p_currency_code, p_pay_basis, p_due_day, p_employee_number)::text);
  v_done jsonb := public.request_begin(p_workspace_id, p_request_id, 'employment_term_save', v_digest);
  v_before public.employment_terms;
  v_open public.employment_terms;
  t public.employment_terms;
  v_revision integer;
begin
  if v_done is not null then
    return v_done;
  end if;
  perform 1 from public.members m where m.workspace_id = p_workspace_id and m.id = p_member_id for update;
  v_me := public.employment_writer(p_workspace_id, p_member_id);
  v_revision := public.employment_revision(p_member_id);
  if p_follows is distinct from v_revision then
    raise exception 'the employment changed since it was read' using errcode = 'DKO05', detail = 'employment_changed';
  end if;
  if p_term_id is not null then
    select * into v_before from public.employment_current(p_member_id) c where c.term_id = p_term_id;
    if v_before.id is null then
      raise exception 'no such terms of this person' using errcode = 'DKO01', detail = 'employment_term_unknown';
    end if;
  end if;
  -- a start stays unknown only where it was: whoever adds a term says from when
  if (p_valid_from is null and (p_term_id is null or v_before.valid_from is not null)) or p_valid_until <= p_valid_from then
    raise exception 'terms have a first day, and end after it' using errcode = 'DKO01', detail = 'employment_dates';
  end if;
  t.monthly_amount_minor := p_monthly_amount_minor;
  if p_monthly_amount_minor is not null then
    select upper(coalesce(nullif(btrim(p_currency_code), ''), w.currency_code)) into t.currency_code
      from public.workspaces w where w.id = p_workspace_id;
    if p_monthly_amount_minor < 0 or t.currency_code is null or t.currency_code !~ '^[A-Z]{3}$' then
      raise exception 'an amount is zero or more, in a currency' using errcode = 'DKO01', detail = 'employment_amount';
    end if;
  end if;
  t.pay_basis := btrim(coalesce(p_pay_basis, ''));
  t.employee_number := btrim(coalesce(p_employee_number, ''));
  t.due_day := p_due_day;
  if char_length(t.pay_basis) > 200 or char_length(t.employee_number) > 60 or p_due_day not between 1 and 31 then
    raise exception 'the pay basis, the number or the due day does not fit' using errcode = 'DKO01', detail = 'employment_details';
  end if;
  t.workspace_id := p_workspace_id;
  t.member_id := p_member_id;
  t.term_id := coalesce(p_term_id, gen_random_uuid());
  t.state := 'stated';
  t.valid_from := p_valid_from;
  t.valid_until := p_valid_until;
  t.cause := 'command';
  t.changed_by := v_me;
  -- the same terms again are no new revision
  if p_term_id is null
     or (v_before.valid_from, v_before.valid_until, v_before.monthly_amount_minor, v_before.currency_code, v_before.pay_basis,
         v_before.due_day, v_before.employee_number)
        is distinct from (t.valid_from, t.valid_until, t.monthly_amount_minor, t.currency_code, t.pay_basis, t.due_day,
                          t.employee_number) then
    -- a raise from next month is one act: the open term before it ends on the day the new one begins. Its author read it, by
    -- the revision they name. A term with an end is never moved
    if p_term_id is null then
      select * into v_open from public.employment_current(p_member_id) c
       where c.valid_until is null and (c.valid_from is null or c.valid_from < p_valid_from);
      if v_open.id is not null then
        v_open.valid_until := p_valid_from;
        v_open.cause := 'command';
        v_open.changed_by := v_me;
        perform public.employment_write(v_open);
      end if;
    end if;
    v_revision := public.employment_write(t);
  end if;
  return public.request_finish(p_workspace_id, p_request_id, 'employment_term_save', v_digest,
    jsonb_build_object('member_id', p_member_id, 'term_id', t.term_id, 'revision', v_revision));
end;
$function$
