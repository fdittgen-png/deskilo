-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.posting_line(p_issuer_site_id uuid, p_role text, p_qualifier text, p_day date, p_amount bigint, p_debit_side boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a record;
  v_on_debit boolean := (p_amount > 0) = p_debit_side;
begin
  if p_amount = 0 then return '[]'::jsonb; end if;
  select * into a from public.posting_account(p_issuer_site_id, p_role, p_qualifier, p_day);
  if a.problem is not null then
    return jsonb_build_array(jsonb_build_object('blocked',
      jsonb_build_object('block', a.problem, 'subject', p_role)));
  end if;
  return jsonb_build_array(jsonb_build_object(
    'role', p_role, 'qualifier', nullif(p_qualifier, ''), 'account_code', a.code,
    'debit_cents', case when v_on_debit then abs(p_amount) else 0 end,
    'credit_cents', case when v_on_debit then 0 else abs(p_amount) end));
end;
$function$
