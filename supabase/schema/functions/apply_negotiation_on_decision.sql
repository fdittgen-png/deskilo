-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.apply_negotiation_on_decision()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_deal public.price_negotiations;
begin
  if new.type <> 'price_negotiation' or new.status = old.status then return new; end if;
  if new.status = 'confirmed' then
    update public.price_negotiations set status = 'superseded', decided_at = now()
     where member_id = new.subject_member_id and status = 'active';
    update public.price_negotiations set status = 'active', decided_at = now()
     where event_id = new.id and status = 'pending'
     returning * into v_deal;
    -- #744 — the occupation is part of the deal: applied on validation,
    -- the previous value kept for the comparison.
    if v_deal.id is not null and v_deal.subscription_pct is not null then
      update public.price_negotiations
         set previous_subscription_pct = (select subscription_pct from public.members where id = v_deal.member_id)
       where id = v_deal.id;
      perform public.member_share_at_once(v_deal.member_id, v_deal.subscription_pct, new.actor_member_id, new.id);
    end if;
  elsif new.status in ('rejected', 'expired', 'withdrawn') then
    update public.price_negotiations set status = 'rejected', decided_at = now()
     where event_id = new.id and status = 'pending';
  end if;
  return new;
end;
$function$
