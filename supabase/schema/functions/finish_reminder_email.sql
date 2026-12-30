-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.finish_reminder_email(p_attempt_id uuid, p_outcome text, p_provider_id text, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_send public.reminder_email_sends;
  v_detail text;
begin
  if p_outcome not in ('accepted', 'refused', 'unconfirmed') then
    raise exception 'unknown outcome %', p_outcome using errcode = '22023';
  end if;
  select * into v_send from public.reminder_email_sends where id = p_attempt_id for update;
  if v_send.id is null then raise exception 'unknown send attempt' using errcode = '22023'; end if;
  -- The invoice row next, as the share and the sweep lock it: what this
  -- level already counts is read under the same lock (#926).
  perform 1 from public.invoices where id = v_send.invoice_id for update;
  -- An outcome is recorded once; a repeat of the same answer is a replay.
  if v_send.state <> 'pending' then
    if v_send.state = p_outcome then return public.reminder_email_send_json(v_send.id); end if;
    raise exception 'this attempt already has its outcome' using errcode = '55000';
  end if;
  update public.reminder_email_sends
     set state = p_outcome, provider_id = left(coalesce(p_provider_id, ''), 200),
         reason = left(coalesce(p_reason, ''), 300), finished_at = public.business_now(v_send.workspace_id)
   where id = v_send.id
  returning * into v_send;
  v_detail := left('e-mail to ' || v_send.recipient
    || case when v_send.provider_id <> '' then '; provider id ' || v_send.provider_id else '' end
    || case when v_send.reason <> '' then '; ' || v_send.reason else '' end, 300);
  insert into public.reminder_attempts (workspace_id, intent_id, channel, outcome, detail)
  values (v_send.workspace_id, v_send.intent_id, 'email',
          case p_outcome when 'accepted' then 'provider_accepted'
                         when 'refused' then 'failed' else 'unknown' end,
          v_detail);
  if p_outcome = 'accepted' then
    perform public.reminder_email_record(v_send.id, 'provider_accepted');
  else
    update public.reminder_intents
       set status = case p_outcome when 'refused' then 'failed' else 'unknown' end
     where id = v_send.intent_id;
  end if;
  return public.reminder_email_send_json(v_send.id);
end;
$function$
