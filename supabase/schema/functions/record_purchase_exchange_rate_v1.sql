-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_purchase_exchange_rate_v1(p_workspace_id uuid, p_purchase_id uuid, p_rate numeric, p_rate_date date, p_source text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_row public.document_exchange_rates;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null then raise exception 'not an active member'; end if;
  if not public.feature_effective(p_workspace_id, 'foreignCurrencyPurchases') then
    raise exception 'purchases in another currency are switched off in this space';
  end if;
  if not (public.has_permission(p_workspace_id, 'managePurchases')
          or public.has_permission(p_workspace_id, 'approveExpenses')) then
    raise exception 'not allowed to record an exchange rate' using errcode = '42501';
  end if;
  v_row := public.purchase_exchange_rate_write(p_workspace_id, p_purchase_id, v_me,
    jsonb_build_object('rate', p_rate::text, 'rate_date', p_rate_date, 'source', p_source));
  update public.document_exchange_rates set recorded_by_member_id = v_me
   where id = v_row.id and recorded_by_member_id is distinct from v_me;
  return jsonb_build_object(
    'document_id', v_row.document_id, 'currency', v_row.currency,
    'functional_currency', v_row.functional_currency, 'rate', v_row.rate::text,
    'rate_date', v_row.rate_date, 'source', v_row.source, 'revision', v_row.revision);
end;
$function$
