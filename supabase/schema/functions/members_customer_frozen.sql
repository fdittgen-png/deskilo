-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.members_customer_frozen()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  -- Until the explicit handover (B2) a customer row never gains a login, by any
  -- path: an invitation bound to it, a claim, or a direct update.
  if tg_op = 'UPDATE' and old.status = 'customer' and new.user_id is not null then
    raise exception 'a billing customer has no login' using errcode = 'DKU01';
  end if;
  -- And it never changes status by a side road (a pause, an exit, a status
  -- command): becoming a member is the explicit handover (B2), which says so.
  if tg_op = 'UPDATE' and old.status = 'customer' and new.status <> 'customer'
     and coalesce(current_setting('deskilo.customer_handover', true), '') <> 'on' then
    raise exception 'a billing customer becomes a member only by the explicit handover' using errcode = 'DKU01';
  end if;
  if new.status <> 'customer' then return new; end if;
  if tg_op = 'INSERT' then
    if new.is_admin or new.is_owner or new.co_owner <> 'none' or new.is_kiosk then
      raise exception 'a billing customer holds no role or door' using errcode = 'DKU01';
    end if;
  -- One road turns a record into a customer: a class guest without a login, a role, a plan, a door or a managed
  -- profile, named by the purchase that sets this transaction's marker. Judged as one answer that is never null, so a
  -- missing value refuses; what the update changes besides the status is judged below with every customer's.
  elsif old.status <> 'customer' and not coalesce(
          old.status = 'exited' and old.origin = 'guest' and new.origin = 'guest' and new.id = old.id
          and old.user_id is null and new.user_id is null
          and not (old.is_admin or old.is_owner or old.co_owner <> 'none' or old.is_kiosk)
          and old.plan_id is null and old.managed_by is null and old.claimed_at is null
          and old.managed_identity = '{}'::jsonb and old.managed_access = '{}'::jsonb
          and current_setting('deskilo.guest_customer', true) = old.id::text, false) then
    raise exception 'a member is not turned into a billing customer' using errcode = 'DKU01';
  elsif (new.is_admin, new.is_owner, new.co_owner, new.is_kiosk, new.plan_id, new.subscription_pct,
         new.overage_policy, new.max_active_reservations, new.can_reserve_level,
         new.max_simultaneous_reservations, new.managed_identity, new.managed_by,
         new.managed_access, new.managed_name, new.claimed_at)
        is distinct from
        (old.is_admin, old.is_owner, old.co_owner, old.is_kiosk, old.plan_id, old.subscription_pct,
         old.overage_policy, old.max_active_reservations, old.can_reserve_level,
         old.max_simultaneous_reservations, old.managed_identity, old.managed_by,
         old.managed_access, old.managed_name, old.claimed_at) then
    raise exception 'a billing customer holds no role, plan, door, booking limit or managed profile'
      using errcode = 'DKU01';
  end if;
  return new;
end
$function$
