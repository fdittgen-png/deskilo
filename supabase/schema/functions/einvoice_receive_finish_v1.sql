-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_receive_finish_v1(p_workspace_id uuid, p_lease_token uuid, p_result jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  -- A refused key stays refused until someone changes it.
  c_after_refusal constant interval := make_interval(hours => 24);
  -- A transient failure: the first retry, doubled per failure in a row, up to the bound.
  c_first_retry constant interval := make_interval(mins => 5);
  c_longest_retry constant interval := make_interval(hours => 6);
  v_kind text := p_result -> 'failure' ->> 'kind';
begin
  if p_result is null or jsonb_typeof(p_result) <> 'object'
     or (v_kind is not null and v_kind not in ('refused', 'unreachable', 'address_refused', 'record_failed')) then
    raise exception 'unknown result' using errcode = 'DK409';
  end if;
  perform 1 from public.einvoice_receive_states s
   where s.workspace_id = p_workspace_id and s.lease_token = p_lease_token for update;
  if not found then return false; end if;
  update public.einvoice_receive_states
     set lease_token = null,
         lease_until = null,
         undelivered = coalesce(p_result -> 'undelivered', '{}'::jsonb),
         failures = case when v_kind is null then 0 else failures + 1 end,
         last_success_at = case when v_kind is null then now() else last_success_at end,
         last_error = case when v_kind is not null then
           jsonb_build_object('kind', v_kind, 'status', (p_result -> 'failure' ->> 'status')::integer) end,
         last_result = jsonb_build_object(
           'complete', coalesce((p_result ->> 'complete')::boolean, false),
           'pages', coalesce((p_result ->> 'pages')::integer, 0),
           'stored', coalesce((p_result ->> 'stored')::integer, 0),
           'known', coalesce((p_result ->> 'known')::integer, 0),
           'unreadable', coalesce((p_result ->> 'unreadable')::integer, 0),
           'skipped', coalesce((p_result ->> 'skipped')::integer, 0)),
         next_attempt_at = case
           when v_kind is null then null
           when v_kind = 'refused' then now() + c_after_refusal
           else now() + least(c_longest_retry, c_first_retry * power(2, least(failures, 16))::integer)
         end
   where workspace_id = p_workspace_id;
  return true;
end;
$function$
