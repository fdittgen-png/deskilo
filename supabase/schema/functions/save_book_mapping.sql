-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_book_mapping(p_workspace_id uuid, p_issuer_site_id uuid, p_role text, p_account_id uuid, p_effective_from date, p_expected_revision integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a public.book_accounts;
  v public.book_mappings;
begin
  perform public.book_write_gate(p_workspace_id, p_issuer_site_id);
  if public.book_role_takes(p_role, 'asset') is null then raise exception 'unknown role' using errcode = '22023'; end if;
  if p_effective_from is null then
    raise exception 'a mapping takes effect from a date' using errcode = '22023';
  end if;
  select * into a from public.book_accounts where id = p_account_id;
  if a.id is null or a.issuer_site_id <> p_issuer_site_id then
    raise exception 'that account is not in this issuer''s chart' using errcode = '42501';
  end if;
  if not a.is_posting then
    raise exception 'a grouping account takes no postings' using errcode = '22023';
  end if;
  if p_role like 'cash\_reason:%' then
    if not exists (select 1 from public.counter_cash_reasons r where r.workspace_id = p_workspace_id and 'cash_reason:' || r.code = p_role) then
      perform public.refuse('DKL13', '{"reason": "reason_unknown"}'::jsonb, 'no such reason in this business');
    end if;
    if a.account_type = 'income' then
      perform public.refuse('DKL13', '{"reason": "reason_account_income"}'::jsonb,
        'money put into or taken out of the drawer is no sale: a cash reason takes no revenue account');
    end if;
    if exists (select 1 from public.book_periods bp where bp.workspace_id = p_workspace_id and bp.reopened_at is null and bp.period_to >= p_effective_from) then
      perform public.refuse('DKL13', '{"reason": "reason_account_closed"}'::jsonb,
        'the account of a cash reason holds from a day after the closed periods: what was filed does not change');
    end if;
  elsif not public.book_role_takes(p_role, a.account_type) then
    raise exception 'role % books to a % account, not %', p_role, public.book_role_account_type(p_role), a.account_type
      using errcode = '22023';
  end if;
  select * into v from public.book_mappings
   where issuer_site_id = p_issuer_site_id and role = p_role and effective_from = p_effective_from
   for update;
  if v.id is null then
    if coalesce(p_expected_revision, -1) <> 0 then
      raise exception 'stale mapping' using errcode = '40001';
    end if;
    insert into public.book_mappings (workspace_id, issuer_site_id, role, account_id, effective_from)
    values (p_workspace_id, p_issuer_site_id, p_role, p_account_id, p_effective_from)
    returning * into v;
  else
    if coalesce(p_expected_revision, -1) <> v.revision then
      raise exception 'stale mapping: someone saved it since you read it' using errcode = '40001';
    end if;
    update public.book_mappings set account_id = p_account_id, revision = v.revision + 1
     where id = v.id returning * into v;
  end if;
  return jsonb_build_object(
    'id', v.id, 'workspace_id', v.workspace_id, 'issuer_site_id', v.issuer_site_id,
    'role', v.role, 'account_id', v.account_id,
    'effective_from', to_char(v.effective_from, 'YYYY-MM-DD'), 'revision', v.revision);
end;
$function$
