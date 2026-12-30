-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sweep_pending_events(p_workspace_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
begin
  if not public.is_member_of(p_workspace_id) then
    raise exception 'not a member';
  end if;
  -- non-destructive (creations/modifications): auto-confirm
  insert into public.event_decisions (event_id, member_id, decision, decided_by_system)
  select e.id, null, 'accept', true from public.events e
    where e.workspace_id = p_workspace_id and e.status = 'pending'
      and e.action in ('created','modified')
      and e.created_at < public.business_now(p_workspace_id) - interval '7 days';
  update public.events
    set status = 'confirmed', decided_at = public.business_now(p_workspace_id)
    where workspace_id = p_workspace_id and status = 'pending'
      and action in ('created','modified')
      and created_at < public.business_now(p_workspace_id) - interval '7 days';
  -- destructive (cancellations) or debits: auto-expire and undo tentative
  update public.reservations r set status = 'cancelled'
    from public.events e
    where e.workspace_id = p_workspace_id and e.status = 'pending'
      and e.action not in ('created','modified')
      and e.created_at < public.business_now(p_workspace_id) - interval '7 days'
      and r.id = e.reservation_id and r.status in ('reserved','checked_in');
  -- #816 — an expired invoice_payment releases what it held, like a reject.
  for v_id in
    select e.id from public.events e
     where e.workspace_id = p_workspace_id and e.status = 'pending'
       and e.type = 'invoice_payment' and public.match_credit_taken_by(e.id) is null
       and e.action not in ('created','modified')
       and e.created_at < public.business_now(p_workspace_id) - interval '7 days'
  loop
    perform public.release_invoice_payment(v_id);
  end loop;
  insert into public.event_decisions (event_id, member_id, decision, decided_by_system)
  select e.id, null, 'reject', true from public.events e
    join lateral (select public.match_credit_taken_by(e.id) as number) taken on taken.number is null
    where e.workspace_id = p_workspace_id and e.status = 'pending'
      and e.action not in ('created','modified')
      and e.created_at < public.business_now(p_workspace_id) - interval '7 days';
  update public.events
    set status = 'expired', decided_at = public.business_now(p_workspace_id)
    where workspace_id = p_workspace_id and status = 'pending'
      and action not in ('created','modified') and public.match_credit_taken_by(id) is null
      and created_at < public.business_now(p_workspace_id) - interval '7 days';
end;
$function$
