-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_limit_retry_after(p_workspace_id uuid, p_client text, p_mutation boolean)
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_limits public.mcp_limits;
  v_minute timestamptz := date_trunc('minute', now(), 'UTC');
  v_day timestamptz := date_trunc('day', now(), 'UTC');
  v_calls integer;
  v_mutations integer;
  v_retry integer;
begin
  select * into v_limits from public.mcp_limits;
  perform pg_advisory_xact_lock(hashtextextended(
    public.installation_id()::text || '|' || auth.uid()::text || '|' || p_client, 1630));
  select count(*), count(*) filter (where mutation) into v_calls, v_mutations
    from public.mcp_usage
   where local_user_id = auth.uid() and client_id = p_client
     and created_at >= v_minute and outcome <> 'rate_limited';
  if v_calls >= coalesce(v_limits.calls_per_minute, 60)
     or (p_mutation and v_mutations >= coalesce(v_limits.mutations_per_minute, 10)) then
    v_retry := ceil(extract(epoch from v_minute + interval '1 minute' - now()))::integer;
  end if;
  if (select count(*) from public.mcp_usage
       where workspace_id = p_workspace_id and created_at >= v_day
         and outcome not in ('denied', 'rate_limited', 'validation_error'))
     >= coalesce(v_limits.workspace_calls_per_day, 10000) then
    v_retry := greatest(coalesce(v_retry, 0),
                        ceil(extract(epoch from v_day + interval '1 day' - now()))::integer);
  end if;
  return case when v_retry is null then null else greatest(v_retry, 1) end;
end;
$function$
