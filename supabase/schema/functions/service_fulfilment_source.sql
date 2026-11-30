-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.service_fulfilment_source(p_workspace uuid, p_kind text, p_id uuid, p_line uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_q public.customer_quotes;
  v_rev public.customer_quote_revisions;
  v_inv public.invoices;
  v_conv public.customer_quote_conversions;
  v_link public.service_fulfilment_invoice_links;
  v_f public.service_fulfilments;
  v_line jsonb;
begin
  if p_kind = 'quote' then
    select * into v_q from public.customer_quotes q
     where q.id = p_id and q.workspace_id = p_workspace;
    if v_q.id is null then
      raise exception 'unknown source' using errcode = 'DKF01', detail = 'quote';
    end if;
    if v_q.status not in ('accepted', 'converted') then
      raise exception 'only an accepted quote is a source' using errcode = 'DKF03', detail = 'not_accepted';
    end if;
    select r.* into v_rev from public.customer_quote_decisions d
      join public.customer_quote_revisions r on r.id = d.revision_id
     where d.quote_id = v_q.id and d.decision = 'accepted';
    select l into v_line from jsonb_array_elements(v_rev.frozen -> 'lines') l
     where l #>> '{commercial,line_id}' = p_line::text limit 1;
    if v_line is null then
      raise exception 'unknown line of the accepted revision' using errcode = 'DKF01', detail = 'line';
    end if;
    return jsonb_build_object('kind', 'quote', 'id', v_q.id, 'revision', v_rev.revision,
      'line_id', p_line, 'subject_id', v_q.subject_member_id,
      'scope', public.service_fulfilment_line_scope(v_line));
  elsif p_kind = 'invoice' then
    select * into v_inv from public.invoices i where i.id = p_id and i.workspace_id = p_workspace;
    if v_inv.id is null then
      raise exception 'unknown source' using errcode = 'DKF01', detail = 'invoice';
    end if;
    if v_inv.total_cents <= 0 then
      raise exception 'a credit note is not a source' using errcode = 'DKF03', detail = 'not_a_service_invoice';
    end if;
    select l into v_line from jsonb_array_elements(v_inv.lines) l
     where l #>> '{commercial,line_id}' = p_line::text limit 1;
    if v_line is null then
      raise exception 'unknown line of the invoice' using errcode = 'DKF01', detail = 'line';
    end if;
    -- A correction invoice cannot fork the engagement: a standalone invoice (the only kind
    -- whose lines carry a commercial line id, and the only kind a quote converts to) is
    -- refused by create_invoice as a replacement (0820), and a monthly replacement's lines
    -- have no commercial line id, so opening from one answers DKF01 above.
    -- billed from a quote: that quote's line is the source
    select * into v_conv from public.customer_quote_conversions c
     where c.invoice_id = v_inv.id and c.workspace_id = p_workspace;
    if v_conv.quote_id is not null then
      return public.service_fulfilment_source(p_workspace, 'quote', v_conv.quote_id, p_line);
    end if;
    -- billed from a direct commitment: that commitment is the source
    select * into v_link from public.service_fulfilment_invoice_links k
     where k.invoice_id = v_inv.id and k.line_id = p_line and k.workspace_id = p_workspace;
    if v_link.id is not null then
      select * into v_f from public.service_fulfilments f where f.id = v_link.fulfilment_id;
      return jsonb_build_object('kind', v_f.source_kind, 'id', v_f.source_id, 'revision', v_f.source_revision,
        'line_id', v_f.source_line_id, 'subject_id', v_f.subject_member_id, 'scope', v_f.scope);
    end if;
    return jsonb_build_object('kind', 'invoice', 'id', v_inv.id, 'revision', null,
      'line_id', p_line, 'subject_id', v_inv.member_id,
      'scope', public.service_fulfilment_line_scope(v_line));
  end if;
  raise exception 'unknown kind of source' using errcode = 'DKF06', detail = 'kind';
end
$function$
