-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: none
-- An export of the books, the file of a client and a note in it carry the day of their business. The check of a month compares the export
-- with the invoices of that business; the note stands beside the client's visits; and how long a file is kept is counted up to the day of
-- the business (client_record_disposal_run_v1), so a file begun on a date far ahead would have been due for disposal at once.
-- For a business without a chosen date nothing changes: business_now is now(). The real moment stays in created_datetime.

create trigger a0_business_time before insert on public.book_exports for each row when (coalesce(current_setting('deskilo.clock', true), '') <> '-') execute function public.business_time_stamp('exported_at');
create trigger a0_business_time before insert on public.client_records for each row when (coalesce(current_setting('deskilo.clock', true), '') <> '-') execute function public.business_time_stamp('created_at');
create trigger a0_business_time before insert on public.client_record_note_revisions for each row when (coalesce(current_setting('deskilo.clock', true), '') <> '-') execute function public.business_time_stamp('written_at');

-- Two businesses that order from each other may stand on two dates. What each said keeps its own date; which came first is told by the
-- real moments, or a seller on a date years ahead would always come last and the wrong side would be asked for an answer.
create function public.interworkspace_change_moment(p_change public.interworkspace_changes, p_order public.interworkspace_orders) returns timestamptz
language sql stable security definer set search_path to 'public' as $function$
  select case when public.workspace_was_dated(p_order.workspace_id) or public.workspace_was_dated(p_order.buyer_workspace_id)
              then p_change.created_datetime -- real time: only the evidence puts what two businesses said in one order
              else p_change.made_at end
$function$;
revoke execute on function public.interworkspace_change_moment(public.interworkspace_changes, public.interworkspace_orders) from public, anon, authenticated;
comment on function public.interworkspace_change_moment(public.interworkspace_changes, public.interworkspace_orders) is 'The moment that puts the changes of an order between two businesses in their order, also when one of them stands on a chosen date.';

-- Replaces one place of a function; a function that somebody changed there meanwhile stops here instead of being changed in half.
create or replace function pg_temp.patch(p_function text, p_old text, p_new text) returns void language plpgsql as $fn$
declare
  v text;
begin
  select pg_get_functiondef(p.oid) into strict v from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = p_function;
  if (length(v) - length(replace(v, p_old, ''))) <> length(p_old) then
    raise exception '%: the anchor is not there exactly once', p_function using errcode = 'DKG11';
  end if;
  execute replace(v, p_old, p_new);
end
$fn$;
revoke execute on function pg_temp.patch(text, text, text) from public, anon;
-- A payment that waited for an approval got the real day of it.
select pg_temp.patch('invoice_part_dated_on_approval', 'p.payment_ledger_id), now())', 'p.payment_ledger_id), public.business_now(p.workspace_id))');
select pg_temp.patch('interworkspace_side', 'order by c.made_at, c.side)', 'order by public.interworkspace_change_moment(c, p_order), c.side)');
select pg_temp.patch('interworkspace_sync', 'order by c.made_at, c.side limit 1', 'order by public.interworkspace_change_moment(c, p_order), c.side limit 1');

select public.set_deskilo_schema_version(1546);
