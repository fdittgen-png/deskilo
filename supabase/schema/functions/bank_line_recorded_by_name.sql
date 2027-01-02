-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_recorded_by_name(l bank_statement_lines)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select string_agg(distinct named.name, ', ')
    from (
      select case when e.id is null then coalesce(c.actor_member_id, r.actor_member_id, l.matched_by_member_id)
                  when not coalesce(public.member_same_person(e.actor_member_id, le.member_id), false) then e.actor_member_id end as member_id
        from public.bank_line_receipts_of(l) got
        join public.ledger_entries le on le.id = got.ledger_id and le.kind = 'credit' and le.category = 'payment'
        left join public.events e on e.id = le.event_id
        left join public.bank_line_customer_payments c on c.line_id = l.id and c.payment_ledger_id = le.id
        left join public.bank_line_receipts r on r.line_id = l.id and r.payment_ledger_id = le.id
       where l.amount_cents > 0
    ) who
   cross join lateral (select nullif(public.bank_line_by_name(who.member_id), '') as name) named
   where who.member_id is not null and not public.member_profile_closed(who.member_id);
$function$
