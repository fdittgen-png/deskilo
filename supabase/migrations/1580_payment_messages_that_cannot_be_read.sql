-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- The operator sees that a payment provider sends messages nobody can read.
--
--   * While the access of a business to Stripe, Mollie, Wero or PayPal is missing, a message about a payment is answered so that it
--     comes again. What stands open is kept once for each business and provider, with the time of its first message, and not
--     once more for each message.
--   * It stands in the list of the jobs, under the one that finds out what became of online payments. That job asks at each
--     run whether the access is there again and takes the line away.

-- ── what stands open ──
-- Keeps that messages of [p_provider] for the business cannot be read, or that they can be again. The latest row of the job's own record
-- holds them all; nothing is written when nothing changes. Answers whether something did.
create function public.payment_messages_unread_v1(p_workspace_id uuid, p_provider text, p_unread boolean)
returns boolean
language plpgsql security definer set search_path = public as $$
declare
  v_job constant text := 'payment-messages';
  v_item text := p_provider || '_messages:' || p_workspace_id;
  v_last public.maintenance_runs;
  v_now timestamptz := clock_timestamp(); -- real time: when a payment provider sent a message that could not be read
begin
  if p_unread is null or p_workspace_id is null or p_provider is null or p_provider not in ('stripe', 'mollie', 'wero', 'paypal') then
    raise exception 'a business, a payment provider and whether its messages can be read are required' using errcode = 'DKN02';
  end if;
  -- two messages at once keep what they say one after the other
  perform pg_advisory_xact_lock(hashtextextended('maintenance_run_keep:' || v_job, 0));
  select * into v_last from public.maintenance_runs r where r.job = v_job order by r.finished_at desc limit 1;
  if p_unread = coalesce(v_last.failures, '[]'::jsonb) @> jsonb_build_array(jsonb_build_object('item', v_item)) then
    return false;
  end if;
  insert into public.maintenance_runs (job, started_at, finished_at, counts, failures)
  values (v_job, v_now, greatest(v_now, v_last.finished_at + make_interval(secs => 0.000001)), '{}'::jsonb,
          (select coalesce(jsonb_agg(f order by f ->> 'since', f ->> 'item'), '[]'::jsonb)
             from jsonb_array_elements(coalesce(v_last.failures, '[]'::jsonb)
                    || case when p_unread then jsonb_build_array(jsonb_build_object('item', v_item, 'reason', 'payment_access_missing', 'since', v_now))
                            else '[]'::jsonb end) f
            where p_unread or f ->> 'item' <> v_item));
  return true;
end;
$$;
revoke execute on function public.payment_messages_unread_v1(uuid, text, boolean) from public, anon, authenticated;
grant execute on function public.payment_messages_unread_v1(uuid, text, boolean) to service_role;

-- Each business and provider whose messages cannot be read. A business that is no longer here is taken off.
create function public.payment_messages_unread_list_v1()
returns table (workspace_id uuid, provider text)
language plpgsql security definer set search_path = public as $$
declare
  v_mark record;
begin
  for v_mark in
    select split_part(f ->> 'item', '_messages:', 1) as provider, split_part(f ->> 'item', '_messages:', 2)::uuid as business
      from (select r.failures from public.maintenance_runs r where r.job = 'payment-messages' order by r.finished_at desc limit 1) l
      cross join lateral jsonb_array_elements(l.failures) f
  loop
    if exists (select 1 from public.workspaces w where w.id = v_mark.business) then
      workspace_id := v_mark.business;
      provider := v_mark.provider;
      return next;
    else
      perform public.payment_messages_unread_v1(v_mark.business, v_mark.provider, false);
    end if;
  end loop;
end;
$$;
revoke execute on function public.payment_messages_unread_list_v1() from public, anon, authenticated;
grant execute on function public.payment_messages_unread_list_v1() to service_role;

-- ── where the operator reads it ──
-- the text p_def with p_old replaced by p_new; null unless p_old stands in it exactly once
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;
do $patch$
declare v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.scheduled_jobs()'::regprocedure),
    $o$$job$select public.payment_reconciliation_tick()$job$, null,$o$,
    $n$$job$select public.payment_reconciliation_tick()$job$, array['payment-messages'],$n$);
  if v_def is null then raise exception 'scheduled_jobs is not the function this was written for' using errcode = 'P0001'; end if;
  execute v_def;
end $patch$;

select public.set_deskilo_schema_version(1580);
