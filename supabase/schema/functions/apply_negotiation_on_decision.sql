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
  v_month date;
  v_first date;
  v_on date;
  v_before int;
begin
  if new.type <> 'price_negotiation' or new.status = old.status then return new; end if;
  if new.status = 'confirmed' then
    update public.price_negotiations set status = 'superseded'
     where member_id = new.subject_member_id and status = 'active';
    update public.price_negotiations set status = 'active', decided_at = public.business_now(new.workspace_id)
     where event_id = new.id and status = 'pending'
     returning * into v_deal;
    -- #744 — the occupation is part of the deal: applied on validation,
    -- the previous value kept for the comparison.
    if v_deal.id is null then return new; end if;
    v_month := date_trunc('month', public.workspace_today(v_deal.workspace_id))::date;
    -- the first day of a month on or after the day the deal begins
    v_first := date_trunc('month', v_deal.valid_from + make_interval(months => 1, days => -1))::date;
    -- the shares of deals that this one replaces before they begin
    update public.member_term_changes c set state = 'cancelled', reason = 'a later deal took its place'
     where c.member_id = v_deal.member_id and c.kind = 'share' and c.state = 'scheduled' and c.due_on >= v_first
       and c.event_id in (select n.event_id from public.price_negotiations n
                           where n.member_id = v_deal.member_id and n.id <> v_deal.id);
    if v_deal.subscription_pct is not null then
      select m.subscription_pct into v_before from public.members m where m.id = v_deal.member_id;
      update public.price_negotiations set previous_subscription_pct = v_before where id = v_deal.id;
      v_on := public.member_first_open_period(v_deal.member_id, v_first);
      if v_first > v_month then
        insert into public.member_term_changes (workspace_id, member_id, kind, to_pct, due_on, state,
          source, requested_by, event_id)
        values (v_deal.workspace_id, v_deal.member_id, 'share', v_deal.subscription_pct, v_on, 'scheduled', 'immediate',
          new.actor_member_id, new.id);
      else
        -- months that have passed and are not invoiced read the share from the day it began
        if v_on < v_month then
          insert into public.member_term_changes (workspace_id, member_id, kind, to_pct, from_pct, due_on, applied_on, state,
            source, requested_by, event_id)
          values (v_deal.workspace_id, v_deal.member_id, 'share', v_deal.subscription_pct,
            public.member_share_as_of(v_deal.member_id, v_on - 1, coalesce(v_before, 100)), v_on,
            public.workspace_today(v_deal.workspace_id), 'applied', 'immediate', new.actor_member_id, new.id);
        end if;
        perform public.member_share_at_once(v_deal.member_id, v_deal.subscription_pct, new.actor_member_id, new.id);
      end if;
    end if;
  elsif new.status in ('rejected', 'expired', 'withdrawn') then
    update public.price_negotiations set status = 'rejected', decided_at = public.business_now(new.workspace_id)
     where event_id = new.id and status = 'pending';
  end if;
  return new;
end;
$function$
