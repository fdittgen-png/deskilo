-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_adjustment_put_v1(p_intent_id uuid, p_kind text, p_number text, p_state text, p_amount_cents bigint DEFAULT NULL::bigint, p_currency text DEFAULT NULL::text, p_occurred_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_reason text DEFAULT NULL::text, p_whole_list_no_other_holds boolean DEFAULT false)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_intent public.payment_intents;
  v_old public.payment_adjustments;
  v_unnumbered uuid;
  v_state text := p_state;
  v_currency text := case when p_amount_cents is not null then upper(p_currency) end;
  v_reason text := case when p_reason ~ '^[A-Za-z0-9_.]{1,60}$' then p_reason end;
begin
  if coalesce(btrim(p_number), '') = '' then
    raise exception 'a report of a refund, a dispute or a fee needs the provider''s number' using errcode = 'DK409';
  end if;
  select * into v_intent from public.payment_intents where id = p_intent_id for update;
  if v_intent.id is null then
    raise exception 'unknown payment' using errcode = 'DK409';
  end if;
  -- the fee of the payment itself stands on the payment (record_provider_fee_v1)
  if p_kind = 'fee' and p_number = v_intent.provider_transaction_id then
    return v_intent.status;
  end if;
  select * into v_old from public.payment_adjustments
   where workspace_id = v_intent.workspace_id and provider = v_intent.provider and kind = p_kind and provider_number = p_number;
  if v_old.intent_id <> v_intent.id then
    raise exception 'this number belongs to another payment' using errcode = 'DK409';
  end if;
  -- Reports come in any order and carry no time of their own. "open" is always the older word: it never replaces a final state. Between two
  -- final states the one just read from the provider holds.
  if p_state = 'open' and v_old.id is not null then
    v_state := v_old.state;
  end if;
  -- a complete list in which nothing else holds money leaves nothing the report without a number could stand for
  if public.payment_adjustment_holds(v_state) or p_whole_list_no_other_holds then
    select id into v_unnumbered from public.payment_adjustments
     where intent_id = v_intent.id and kind = p_kind and provider_number is null;
    if v_old.id is null then
      v_old.id := v_unnumbered;
    else
      -- the number has its record already: the report without one is that record and goes
      -- what a person said of it belongs to the numbered record from now on
      update public.payment_adjustment_answers s
         set adjustment_id = v_old.id,
             position = s.position - (select max(n.position) from public.payment_adjustment_answers n where n.adjustment_id = v_unnumbered)
                          + coalesce((select least(min(o.position), 1) from public.payment_adjustment_answers o where o.adjustment_id = v_old.id), 1) - 1,
             turns = case when s.turns = (select u.turns from public.payment_adjustments u where u.id = v_unnumbered)
                          then v_old.turns + (public.payment_adjustment_holds(v_state) <> public.payment_adjustment_holds(v_old.state))::integer
                          else -1 end
       where s.adjustment_id = v_unnumbered;
      delete from public.payment_adjustments where id = v_unnumbered;
    end if;
  end if;
  if v_old.id is null then
    insert into public.payment_adjustments
      (workspace_id, intent_id, provider, provider_number, kind, amount_cents, currency, state, occurred_at, reason)
    values (v_intent.workspace_id, v_intent.id, v_intent.provider, p_number, p_kind, p_amount_cents, v_currency, v_state, p_occurred_at, v_reason);
  else
    update public.payment_adjustments
       set provider_number = p_number,
           state = v_state,
           amount_cents = coalesce(p_amount_cents, amount_cents),
           currency = coalesce(v_currency, currency),
           occurred_at = coalesce(p_occurred_at, occurred_at),
           reason = coalesce(v_reason, reason),
           last_reported_at = now()
     where id = v_old.id;
  end if;
  return public.payment_follows_adjustments(v_intent.id);
end;
$function$
