-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_late_note_v1(p_provider text, p_number text, p_kind text, p_intent uuid DEFAULT NULL::uuid, p_workspace uuid DEFAULT NULL::uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v public.payment_intents;
  v_business uuid := p_workspace;
begin
  if p_workspace is null then
    select * into v from public.payment_intents i
     where (i.provider = p_provider and i.order_id = p_number) or i.id = p_intent order by (i.id = p_intent) desc nulls last limit 1;
    v_business := v.workspace_id;
  end if;
  if v_business is null or not public.business_moved_away(v_business) then return false; end if;
  -- a payment that ended without money, and one that was booked before the business left, are nothing to look after
  if p_kind = 'none' or (p_kind = 'payment' and v.status in ('captured', 'reversed')) then return true; end if;
  insert into public.business_late_payments (workspace_id, provider, number, kind, by_itself, arrived_on)
  -- the new server can ask only for a payment whose number it has
  values (v_business, p_provider, p_number, p_kind, p_kind = 'payment' and v.order_id is not distinct from p_number, public.workspace_today(v_business))
  on conflict (workspace_id, provider, number, kind) do nothing;
  return true;
end
$function$
