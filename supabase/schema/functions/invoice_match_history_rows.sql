-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_match_history_rows()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_subject text := case tg_table_name when 'invoice_matches' then 'match' else 'part' end;
  v_status text;
begin
  if tg_op = 'DELETE' then
    perform public.invoice_match_history_write(old.workspace_id, v_subject, old.id, old.invoice_id,
      'delete', to_jsonb(old));
    return null;
  end if;
  perform public.invoice_match_history_write(new.workspace_id, v_subject, new.id, new.invoice_id,
    lower(tg_op), to_jsonb(new));
  if tg_op = 'INSERT' and new.event_id is not null then
    select e.status into v_status from public.events e where e.id = new.event_id;
    if v_status is not null then
      perform public.invoice_match_history_write(new.workspace_id, 'event', new.event_id, new.invoice_id,
        'status', jsonb_build_object('status', v_status));
    end if;
  end if;
  return null;
end;
$function$
