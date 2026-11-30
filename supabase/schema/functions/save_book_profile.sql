-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_book_profile(p_workspace_id uuid, p_issuer_site_id uuid, p_authority_mode text, p_external_system text, p_functional_currency text, p_fiscal_year_start_month integer, p_fiscal_year_start_day integer, p_accounting_basis text, p_effective_from date, p_expected_revision integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v public.book_profiles;
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'manageBilling') then
    raise exception 'only someone who manages billing sets the books' using errcode = '42501';
  end if;
  if not public.feature_operation_allowed(p_workspace_id, 'accountingBook', 'accept_new') then
    raise exception 'the accounting book is not switched on' using errcode = '42501';
  end if;
  if not exists (select 1 from public.sites s
                  where s.id = p_issuer_site_id and s.workspace_id = p_workspace_id) then
    raise exception 'the issuer is not a site of this workspace' using errcode = '42501';
  end if;
  if p_authority_mode is null or p_authority_mode not in ('pre_accounting', 'local_book', 'external_book') then
    raise exception 'unknown authority mode' using errcode = '22023';
  end if;
  if p_authority_mode = 'external_book' and btrim(coalesce(p_external_system, '')) = '' then
    raise exception 'an external book names the system that stays authoritative' using errcode = '22023';
  end if;
  if p_functional_currency is null or p_functional_currency !~ '^[A-Z]{3}$' then
    raise exception 'a currency is three capital letters' using errcode = '22023';
  end if;
  if p_accounting_basis is null or p_accounting_basis not in ('accrual', 'cash') then
    raise exception 'unknown accounting basis' using errcode = '22023';
  end if;
  -- A fiscal year starts on a day every year has: never 29 February.
  if p_fiscal_year_start_month is null or p_fiscal_year_start_day is null
     or p_fiscal_year_start_month not between 1 and 12 or p_fiscal_year_start_day < 1
     or p_fiscal_year_start_day > extract(day from (make_date(2026, p_fiscal_year_start_month, 1)
                                                    + interval '1 month - 1 day'))::int then
    raise exception 'a fiscal year starts on a day every year has' using errcode = '22023';
  end if;
  if p_effective_from is null then
    raise exception 'a book profile takes effect from a date' using errcode = '22023';
  end if;
  -- #1869 B: a local book cannot start before the roles it posts to are
  -- mapped for its first day.
  if p_authority_mode = 'local_book' and exists (
       select 1 from unnest(array['customers', 'revenue', 'bank']) r(role)
        where not exists (
          select 1 from public.book_mappings m
           where m.issuer_site_id = p_issuer_site_id and m.role = r.role
             and m.effective_from <= p_effective_from)) then
    raise exception 'map the customers, revenue and bank accounts before the book starts'
      using errcode = '22023';
  end if;

  select * into v from public.book_profiles
   where issuer_site_id = p_issuer_site_id and effective_from = p_effective_from
   for update;
  if v.id is null then
    if coalesce(p_expected_revision, -1) <> 0 then
      raise exception 'stale book profile: it was removed or never saved' using errcode = '40001';
    end if;
    insert into public.book_profiles (workspace_id, issuer_site_id, authority_mode, external_system,
        functional_currency, fiscal_year_start_month, fiscal_year_start_day, accounting_basis, effective_from)
    values (p_workspace_id, p_issuer_site_id, p_authority_mode, btrim(coalesce(p_external_system, '')),
        p_functional_currency, p_fiscal_year_start_month, p_fiscal_year_start_day, p_accounting_basis,
        p_effective_from)
    returning * into v;
  else
    if coalesce(p_expected_revision, -1) <> v.revision then
      raise exception 'stale book profile: someone saved it since you read it' using errcode = '40001';
    end if;
    update public.book_profiles
       set authority_mode = p_authority_mode, external_system = btrim(coalesce(p_external_system, '')),
           functional_currency = p_functional_currency,
           fiscal_year_start_month = p_fiscal_year_start_month,
           fiscal_year_start_day = p_fiscal_year_start_day,
           accounting_basis = p_accounting_basis, revision = v.revision + 1
     where id = v.id
     returning * into v;
  end if;
  return jsonb_build_object(
      'id', v.id, 'workspace_id', v.workspace_id, 'issuer_site_id', v.issuer_site_id,
      'authority_mode', v.authority_mode, 'external_system', v.external_system,
      'functional_currency', v.functional_currency,
      'fiscal_year_start_month', v.fiscal_year_start_month,
      'fiscal_year_start_day', v.fiscal_year_start_day,
      'accounting_basis', v.accounting_basis,
      'effective_from', to_char(v.effective_from, 'YYYY-MM-DD'),
      'revision', v.revision);
end;
$function$
