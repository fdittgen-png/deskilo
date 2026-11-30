-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.financial_receipt_replay_v1(p_workspace_id uuid, p_actor uuid, p_request_id uuid, p_kind text, p_digest text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_old public.financial_command_receipts;
begin
  perform pg_advisory_xact_lock(hashtextextended(
    'financial_command:' || p_workspace_id::text || ':' || p_actor::text
      || ':' || p_request_id::text, 0));
  select * into v_old from public.financial_command_receipts r
   where r.workspace_id = p_workspace_id
     and r.actor_member_id = p_actor and r.request_id = p_request_id;
  if not found then return null; end if;
  if v_old.command_kind <> p_kind or v_old.payload_digest <> p_digest then
    raise exception 'request conflict: this request id was used for another command';
  end if;
  return v_old.invoice_id;
end;
$function$
