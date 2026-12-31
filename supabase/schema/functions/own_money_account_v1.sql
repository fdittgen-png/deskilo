-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.own_money_account_v1(p_line_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  l public.bank_statement_lines;
  v_site uuid;
  v_code text;
begin
  select * into l from public.bank_statement_lines where id = p_line_id;
  perform public.bank_import_actor(l.workspace_id, 'read');
  v_site := (public.default_site(l.workspace_id)).id;
  if v_site is null or not public.feature_effective(l.workspace_id, 'accountingBook')
     or (select p.authority_mode from public.book_profiles p where p.issuer_site_id = v_site and p.effective_from <= l.value_date
          order by p.effective_from desc limit 1) = 'external_book' then
    return '{"asked": false, "code": null, "name": null}'::jsonb;
  end if;
  select a.code into v_code
    from public.posting_account(v_site, 'own_money', case when l.amount_cents > 0 then 'in' else 'out' end, l.value_date) a
   where a.problem is null;
  return jsonb_build_object('asked', true, 'code', v_code,
    'name', (select b.name from public.book_accounts b where b.issuer_site_id = v_site and b.code = v_code));
end;
$function$
