-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.class_withdraw_v1(p_workspace uuid, p_request_id uuid, p_purchase uuid, p_statement text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  actor uuid := public.class_account_v1();
  v_pp public.session_place_purchases;
  v_n public.session_withdrawal_notices;
  v_terms jsonb;
begin
  if p_request_id is null or p_purchase is null then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'a notice names its request and its purchase');
  end if;
  if char_length(btrim(coalesce(p_statement, ''))) > 1000 then
    perform public.refuse('DKO08', '{"reason": "message_too_long", "max": 1000}'::jsonb, 'the notice is too long');
  end if;
  -- two notices of one purchase at once: the second waits here, then finds the first
  perform pg_advisory_xact_lock(hashtextextended('session_withdrawal:' || p_purchase::text, 0));
  select * into v_pp from public.session_place_purchases d where d.workspace_id = p_workspace and d.id = p_purchase;
  if v_pp.id is null or not public.class_purchase_of_account(v_pp, actor) then
    perform public.refuse('DKN01', null, 'no purchase of yours');
  end if;
  select * into v_n from public.session_withdrawal_notices n where n.workspace_id = p_workspace and n.request_id = p_request_id;
  if v_n.purchase_id is distinct from p_purchase and v_n.id is not null then
    perform public.refuse('DKO10', null, 'this request id already holds another request');
  end if;
  select * into v_n from public.session_withdrawal_notices n where n.purchase_id = p_purchase;
  if v_n.id is not null then
    return public.session_withdrawal_answer(v_n) || jsonb_build_object('replayed', true);
  end if;
  if v_pp.state = 'lapsed' then
    perform public.refuse('DKO08', '{"reason": "withdraw_ended"}'::jsonb, 'this purchase ended unpaid');
  end if;
  v_terms := public.class_purchase_terms(v_pp);
  if v_terms ->> 'state' = 'excepted' then
    perform public.refuse('DKO08', '{"reason": "withdraw_dated_class"}'::jsonb, 'a class of a fixed date is left out');
  end if;
  if (v_terms ->> 'until')::date < public.workspace_today(p_workspace) then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'withdraw_closed', 'until', v_terms ->> 'until'),
                          'the last day to send a notice is over');
  end if;
  insert into public.session_withdrawal_notices (workspace_id, purchase_id, entitlement_id, invoice_id, account_id, request_id,
                                                 pass_name, statement, purchased_on, market, rule, rule_id, until_on)
  select p_workspace, v_pp.id, v_pp.entitlement_id, v_pp.invoice_id, actor, p_request_id, e.product ->> 'name',
         btrim(coalesce(p_statement, '')), (v_terms ->> 'purchased_on')::date, v_terms ->> 'market', v_terms ->> 'state',
         (v_terms ->> 'rule_id')::uuid, (v_terms ->> 'until')::date
    from public.session_entitlements e where e.id = v_pp.entitlement_id
  returning * into v_n;
  -- an unpaid place is let go whatever the market says: the person may release it at any time
  if v_n.rule = 'open' or v_pp.state = 'held' then
    perform public.session_withdrawal_follow(v_n.id);
  end if;
  return public.session_withdrawal_answer(v_n) || jsonb_build_object('replayed', false);
end;
$function$
