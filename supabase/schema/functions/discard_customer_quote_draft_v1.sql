-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.discard_customer_quote_draft_v1(p_workspace_id uuid, p_quote_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_q public.customer_quotes;
  v_rev public.customer_quote_revisions;
begin
  perform public.customer_quote_actor(p_workspace_id);
  select * into v_q from public.customer_quotes
   where id = p_quote_id and workspace_id = p_workspace_id for update;
  if v_q.id is null then raise exception 'unknown quote' using errcode = 'DKQ01'; end if;
  select * into v_rev from public.customer_quote_revisions r
   where r.quote_id = v_q.id and r.status = 'draft' order by r.revision desc limit 1;
  if v_rev.id is null then raise exception 'there is no draft to discard' using errcode = 'DKQ03'; end if;
  delete from public.customer_quote_revisions where id = v_rev.id;
  if v_q.status = 'draft' then delete from public.customer_quotes where id = v_q.id; end if;
  return jsonb_build_object('quote_id', v_q.id, 'discarded', true);
end
$function$
