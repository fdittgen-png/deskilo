-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- The bills of a month in one call, and old form timings deleted once a day.
--
--   * preview_invoices_v1 answers, for up to 100 people of a business, the lines and the total preview_invoice answers
--     for each of them. Who may see the bills of others may ask, nobody else. A person with nothing in the month and a
--     person of another business are left out; one whose bill cannot be computed is named as failed.
--   * submit_trace_timings_v1 only stores. trace_timings_purge, once a day, deletes what is older than the setting
--     trace.timings_retention_days.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

create or replace function public.preview_invoices_v1(p_workspace_id uuid, p_period text, p_member_ids uuid[])
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_tz text;
  v_first date;
  v_id uuid;
  v_lines jsonb;
  v_total int;
  v_out jsonb := '[]'::jsonb;
begin
  -- the rights preview_invoice asks for the bill of somebody else
  if not (public.has_permission(p_workspace_id, 'viewFinances') or public.has_permission(p_workspace_id, 'issueInvoices')) then
    perform public.refuse('DKN01', null, 'not allowed to preview the charges of others');
  end if;
  if p_period is null or p_period !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' then
    perform public.refuse('DKG11', '{"field": "period", "reason": "not_a_month"}'::jsonb, 'period must be a month YYYY-MM');
  end if;
  if cardinality(p_member_ids) > 100 then
    perform public.refuse('DKG11', '{"field": "member_ids", "reason": "too_many"}'::jsonb, 'at most 100 people in one call');
  end if;
  select w.timezone into v_tz from public.workspaces w where w.id = p_workspace_id;
  v_first := to_date(p_period || '-01', 'YYYY-MM-DD');

  -- Only whoever may have something in the month is computed. A bill is made of the fee, the entries of the account and
  -- what the bookings cost: without an entry, a booking, terms frozen by an invoice, a fee agreed with the person and a
  -- band with a fee at their share, it is empty. The window of the bookings is a day wider on each side than the month
  -- in any time zone, and an agreed fee counts whatever its first day: in doubt the bill is computed.
  for v_id in
    select m.id
      from public.members m
     where m.workspace_id = p_workspace_id
       and m.id = any(p_member_ids)
       and (exists (select 1 from public.ledger_entries le where le.member_id = m.id and le.period = p_period)
         or exists (select 1 from public.reservations r
                     where r.member_id = m.id
                       and r.starts_at >= v_first - interval '1 day'
                       and r.starts_at < v_first + interval '1 month 1 day')
         or exists (select 1 from public.member_period_terms t where t.member_id = m.id and t.period = p_period)
         -- nobody owes a fee for a month before they joined
         or ((p_period < to_char(m.joined_at at time zone v_tz, 'YYYY-MM')) is not true
             and (exists (select 1 from public.price_negotiations n
                           where n.member_id = m.id and n.status = 'active' and n.fee_cents is not null)
               or exists (select 1
                            from public.member_pct_in(m.id, v_first, coalesce(m.subscription_pct, 100)) as share(pct)
                            join public.fee_bands b on b.workspace_id = p_workspace_id
                                                   and b.from_pct < share.pct and share.pct <= b.to_pct
                           where b.fee_cents > 0))))
     order by m.id
  loop
    begin
      v_lines := public.invoice_lines_for(v_id, p_period);
      if jsonb_array_length(v_lines) > 0 then
        select coalesce(sum((l ->> 'amount_cents')::int), 0) into v_total from jsonb_array_elements(v_lines) l;
        v_out := v_out || jsonb_build_object('member_id', v_id, 'lines', v_lines, 'total_cents', v_total);
      end if;
    -- others leaves out a call stopped by the time limit (57014): that one ends the whole call
    exception when others then
      raise warning 'preview_invoices_v1: the bill of % for % could not be computed (%)', v_id, p_period, sqlstate;
      v_out := v_out || jsonb_build_object('member_id', v_id, 'failed', true);
    end;
  end loop;
  return jsonb_build_object('members', v_out);
end;
$fn$;
revoke execute on function public.preview_invoices_v1(uuid, text, uuid[]) from public, anon;
grant execute on function public.preview_invoices_v1(uuid, text, uuid[]) to authenticated;

-- Deletes the form timings older than the installation keeps them; answers how many.
create or replace function public.trace_timings_purge()
returns integer language plpgsql security definer set search_path = public as $fn$
declare
  v_keep_days integer := (public.setting_value(null, 'trace.timings_retention_days') #>> '{}')::integer;
  v_deleted integer;
begin
  delete from public.trace_timings where reported_at < now() - make_interval(days => v_keep_days);
  get diagnostics v_deleted = row_count;
  return v_deleted;
end;
$fn$;
revoke execute on function public.trace_timings_purge() from public, anon, authenticated;
grant execute on function public.trace_timings_purge() to service_role;

do $patch$
declare
  v_def text := pg_get_functiondef('public.submit_trace_timings_v1(uuid, jsonb, jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  v_keep_days integer := (public.setting_value(null, 'trace.timings_retention_days') #>> '{}')::integer;
$o$, '');
  v_def := pg_temp.anchor_replace(v_def,
    $o$  delete from public.trace_timings where reported_at < now() - make_interval(days => v_keep_days);
$o$, '');
  if v_def is null then
    raise exception 'an anchor of submit_trace_timings_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

do $cron$
begin
  create extension if not exists pg_cron;
  perform cron.unschedule('deskilo-trace-timings-retention')
    where exists (select 1 from cron.job where jobname = 'deskilo-trace-timings-retention');
  perform cron.schedule('deskilo-trace-timings-retention', '50 3 * * *', $job$select public.trace_timings_purge()$job$);
exception when others then
  raise notice 'pg_cron unavailable (%): an operator runs trace_timings_purge() instead', sqlerrm;
end
$cron$;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1324);
