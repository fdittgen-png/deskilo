-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_messages_unread_v1(p_workspace_id uuid, p_provider text, p_unread boolean)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
