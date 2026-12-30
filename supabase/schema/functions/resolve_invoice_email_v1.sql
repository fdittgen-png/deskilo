-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.resolve_invoice_email_v1(p_workspace_id uuid, p_attempt_id uuid, p_delivered boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  -- A technical bound, not a business value: far beyond any live attempt.
  c_stuck constant interval := interval '10 minutes';
  v_actor public.members;
  v_send public.invoice_email_sends;
begin
  if auth.uid() is null or public.mcp_is_delegated() then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  begin
    v_actor := public.issuing_member(p_workspace_id);
  exception when others then
    raise exception 'not allowed' using errcode = '42501';
  end;
  select * into v_send from public.invoice_email_sends
   where id = p_attempt_id and workspace_id = p_workspace_id for update;
  if v_send.id is null then raise exception 'unknown send attempt' using errcode = '22023'; end if;
  if not (v_send.state = 'unconfirmed'
          or (v_send.state = 'pending' and v_send.created_datetime < now() - c_stuck)) then
    raise exception 'only an unconfirmed e-mail is decided by hand' using errcode = '22023';
  end if;
  update public.invoice_email_sends
     set state = case when p_delivered then 'delivered' else 'not_delivered' end,
         resolved_by_member_id = v_actor.id,
         finished_at = coalesce(finished_at, public.business_now(v_send.workspace_id))
   where id = v_send.id;
  return public.invoice_email_send_json(v_send.id);
end;
$function$
