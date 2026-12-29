-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mark_payment_reversed(p_provider text, p_order_id text, p_reason text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_intent public.payment_intents;
  v_kind text := case when p_reason ~* '(dispute|chargeback)' then 'dispute' else 'refund' end;
begin
  select * into v_intent from public.payment_intents where provider = p_provider and order_id = p_order_id for update;
  if v_intent.id is null then return null; end if;
  if not exists (select 1 from public.payment_adjustments a where a.intent_id = v_intent.id and a.kind = v_kind
                    and public.payment_adjustment_holds(a.state)) then
    insert into public.payment_adjustments (workspace_id, intent_id, provider, kind, state, reason)
    values (v_intent.workspace_id, v_intent.id, v_intent.provider, v_kind, case v_kind when 'dispute' then 'open' else 'done' end,
            substring(p_reason from '^[A-Za-z0-9_.]{1,60}'));
  end if;
  return public.payment_follows_adjustments(v_intent.id, p_reason);
end;
$function$
