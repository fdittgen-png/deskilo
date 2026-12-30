-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- The record of chosen dates names the person beside the real moment, the platform owner sees which businesses stand still because a
-- job of their day failed, and a payment provider is asked nothing with a live key while a business has a chosen date.

create or replace function pg_temp.patch(p_function text, p_old text, p_new text) returns void language plpgsql as $fn$
declare
  v text := pg_get_functiondef((select p.oid from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = p_function));
begin
  if (length(v) - length(replace(v, p_old, ''))) <> length(p_old) then
    raise exception '%: the anchor is not there exactly once', p_function using errcode = 'DKG11';
  end if;
  execute replace(v, p_old, p_new);
end
$fn$;
revoke execute on function pg_temp.patch(text, text, text) from public, anon;

-- ── 1. who changed the date ──────────────────────────────────────────────────────────────────────────────────────────
-- Only who may choose the date reads this record, and both of them see the names of the people of the business already.
select pg_temp.patch('workspace_clock_days_v1', 'select h.revision, h.changed_at, h.changed_by, ', $a$select h.revision, h.changed_at, h.changed_by,
             -- empty: the person is not in this business now; '': they are, and gave no name
             (select coalesce(nullif(public.profile_full_name(p), ''), p.display_name, '')
                from public.members m left join public.profiles p on p.id = m.user_id
               where m.workspace_id = h.workspace_id and m.user_id = h.changed_by and m.status in ('active', 'paused') limit 1) as changed_by_name,
             $a$);

-- ── 2. whose day is stuck ────────────────────────────────────────────────────────────────────────────────────────────
create function public.stuck_business_days_v1() returns jsonb
language plpgsql stable security definer set search_path to 'public' as $function$
begin
  if public.mcp_is_delegated() or not public.is_platform_owner() then
    perform public.refuse('DKN01', null, 'only the platform owner reads which businesses stand still');
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('workspace_id', w.id, 'name', w.name, 'day', s.day, 'job', s.job, 'code', s.code, 'reason', s.reason) order by w.name, w.id)
      from (select distinct on (d.workspace_id) d.workspace_id, d.day, d.job, d.code, d.reason
              from public.workspace_clock_days d
              join public.workspace_clocks c on c.workspace_id = d.workspace_id and c.chosen_at is not null
             where d.outcome = 'failed' and d.counts
               and d.day = (c.stands_at at time zone public.workspace_zone(d.workspace_id))::date + 1
             order by d.workspace_id, d.place) s
      join public.workspaces w on w.id = s.workspace_id), '[]'::jsonb);
end
$function$;
comment on function public.stuck_business_days_v1() is 'The test businesses whose chosen date waits because a job of their next day failed: name, day, job and code, nothing they hold. For the platform owner only.';
revoke execute on function public.stuck_business_days_v1() from public, anon;
grant execute on function public.stuck_business_days_v1() to authenticated;

-- ── 3. payment providers ─────────────────────────────────────────────────────────────────────────────────────────────
create function public.payment_provider_open(p_workspace_id uuid, p_provider text) returns boolean
language sql stable security definer set search_path to 'public' as $function$
  select not public.workspace_has_chosen_date(p_workspace_id)
      or exists (select 1 from public.payment_credentials c
                  where c.workspace_id = p_workspace_id and c.provider = p_provider
                    and case p_provider
                          when 'stripe' then c.config ->> 'secret_key' ~ '^(sk|rk)_test_'
                          when 'mollie' then c.config ->> 'api_key' ~ '^test_'
                          when 'wero' then c.config ->> 'api_key' ~ '^test_'
                          -- without a word of its own the server decides, and may mean the live one
                          when 'paypal' then c.config ->> 'env' <> 'live' end)
$function$;
comment on function public.payment_provider_open(uuid, text) is 'Whether this payment provider may be asked for the business now: always in real time, with a chosen date only over the test access of the provider.';
revoke execute on function public.payment_provider_open(uuid, text) from public, anon, authenticated;

create function public.refuse_payment_provider_v1(p_workspace_id uuid, p_provider text) returns void
language plpgsql volatile security definer set search_path to 'public' as $function$
begin
  if not public.payment_provider_open(p_workspace_id, p_provider) then
    perform public.refuse_outside_with_chosen_date(p_workspace_id, 'payment_provider');
  end if;
end
$function$;
comment on function public.refuse_payment_provider_v1(uuid, text) is 'Asked by the functions of the server right before they use the stored key of a payment provider: refuses a live one with DKT05 while the business has a chosen date.';
revoke execute on function public.refuse_payment_provider_v1(uuid, text) from public, anon, authenticated;
grant execute on function public.refuse_payment_provider_v1(uuid, text) to service_role;

-- The two runs that ask providers by themselves leave such a business out; with real time again its turn comes as before.
select pg_temp.patch('settlement_poll_claim_v1', $a$and public.feature_effective(p.workspace_id, 'onlinePayments')$a$,
  $a$and public.feature_effective(p.workspace_id, 'onlinePayments') and public.payment_provider_open(p.workspace_id, p_provider)$a$);
-- an attempt no provider ever heard of is ended without asking anybody
select pg_temp.patch('payment_reconciliation_due', 'where public.payment_open_lifetime(i.provider) is not null',
  $a$where public.payment_open_lifetime(i.provider) is not null
     and (i.order_id like 'pending:%' or public.payment_provider_open(i.workspace_id, i.provider))$a$);

select public.set_deskilo_schema_version(1549);
