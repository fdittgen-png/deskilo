-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_national_channel_acceptance_v1(p_workspace_id uuid, p_country text, p_channel text, p_environment text, p_receipt jsonb, p_accepted_at timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_cc text := upper(btrim(coalesce(p_country, '')));
  v_id uuid;
begin
  if not exists (select 1 from public.workspaces w where w.id = p_workspace_id) then
    raise exception 'unknown workspace';
  end if;
  if not coalesce((public.issuing_gate_of_on(v_cc, public.business_country_day(p_workspace_id)) ->> 'national_channel_required')::boolean, false) then
    raise exception 'no national channel is required for %', v_cc;
  end if;
  if p_accepted_at is null or p_accepted_at > now() + interval '5 minutes' then -- real time: the receipt of an outside channel
    raise exception 'the acceptance needs its time, not in the future';
  end if;
  insert into public.national_channel_acceptances
    (workspace_id, country_code, channel, environment, receipt, accepted_at)
  values (p_workspace_id, v_cc, p_channel, p_environment,
          case when p_receipt is null or p_receipt = '{}'::jsonb then p_receipt
               else p_receipt || jsonb_build_object('binding',
                      public.national_channel_binding(p_workspace_id, p_channel)) end,
          p_accepted_at)
  on conflict (workspace_id, country_code, channel, environment) do update
    set receipt = excluded.receipt, accepted_at = excluded.accepted_at
    where public.national_channel_acceptances.accepted_at < excluded.accepted_at
  returning id into v_id;
  return jsonb_build_object('recorded', v_id is not null,
                            'gate_open', public.national_channel_accepted(p_workspace_id, v_cc));
end;
$function$
