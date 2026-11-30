-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.cancel_customer_quote_v1(p_workspace_id uuid, p_quote_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_q public.customer_quotes;
begin
  perform public.customer_quote_actor(p_workspace_id);
  select * into v_q from public.customer_quotes
   where id = p_quote_id and workspace_id = p_workspace_id for update;
  if v_q.id is null then raise exception 'unknown quote' using errcode = 'DKQ01'; end if;
  if v_q.status <> 'sent' then
    raise exception 'only a sent quote is cancelled' using errcode = 'DKQ03';
  end if;
  update public.customer_quotes set status = 'cancelled' where id = v_q.id;
  return jsonb_build_object('quote_id', v_q.id, 'status', 'cancelled');
end
$function$
