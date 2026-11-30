-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reservations_rebalance_credits()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if tg_op in ('UPDATE', 'DELETE') then
    -- A booking that was cancelled, moved or deleted: its old member-month.
    perform public.rebalance_member_credits(old.member_id, old.starts_at, old.id);
  end if;
  if tg_op in ('INSERT', 'UPDATE') then
    perform public.rebalance_member_credits(new.member_id, new.starts_at, new.id);
  end if;
  return null;
end $function$
