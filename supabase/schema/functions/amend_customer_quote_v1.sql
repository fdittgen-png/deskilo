-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.amend_customer_quote_v1(p_workspace_id uuid, p_quote_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_q public.customer_quotes;
  v_last public.customer_quote_revisions;
  v_new public.customer_quote_revisions;
begin
  perform public.customer_quote_actor(p_workspace_id);
  select * into v_q from public.customer_quotes
   where id = p_quote_id and workspace_id = p_workspace_id for update;
  if v_q.id is null then raise exception 'unknown quote' using errcode = 'DKQ01'; end if;
  if v_q.status <> 'sent' then
    raise exception 'only a sent quote is amended' using errcode = 'DKQ03';
  end if;
  if exists (select 1 from public.customer_quote_revisions r where r.quote_id = v_q.id and r.status = 'draft') then
    raise exception 'an amendment is already open' using errcode = 'DKQ03';
  end if;
  select * into v_last from public.customer_quote_revisions r
   where r.quote_id = v_q.id order by r.revision desc limit 1;
  insert into public.customer_quote_revisions
    (quote_id, workspace_id, revision, issued_on, valid_until, buyer_reference, purchase_order, notes, lines, payment_term_profile_id,
     header)
  values (v_q.id, v_q.workspace_id, v_last.revision + 1,
          greatest(v_last.issued_on, public.workspace_today(v_q.workspace_id)),
          greatest(v_last.valid_until, public.workspace_today(v_q.workspace_id)),
          v_last.buyer_reference, v_last.purchase_order, v_last.notes, v_last.frozen -> 'lines_input', v_last.payment_term_profile_id,
          v_last.header)
  returning * into v_new;
  return jsonb_build_object('quote_id', v_q.id, 'revision', v_new.revision, 'version', v_new.draft_version);
end
$function$
