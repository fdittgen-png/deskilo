-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.finish_invoice_email(p_attempt_id uuid, p_outcome text, p_provider_id text, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_send public.invoice_email_sends;
begin
  if p_outcome not in ('accepted', 'refused', 'unconfirmed') then
    raise exception 'unknown outcome %', p_outcome using errcode = '22023';
  end if;
  select * into v_send from public.invoice_email_sends where id = p_attempt_id for update;
  if v_send.id is null then raise exception 'unknown send attempt' using errcode = '22023'; end if;
  -- An outcome is recorded once; a repeat of the same answer is a replay.
  if v_send.state <> 'pending' then
    if v_send.state = p_outcome then return public.invoice_email_send_json(v_send.id); end if;
    raise exception 'this attempt already has its outcome' using errcode = '55000';
  end if;
  update public.invoice_email_sends
     set state = p_outcome, provider_id = left(coalesce(p_provider_id, ''), 200),
         reason = left(coalesce(p_reason, ''), 300), finished_at = public.business_now(v_send.workspace_id)
   where id = v_send.id;
  return public.invoice_email_send_json(v_send.id);
end;
$function$
