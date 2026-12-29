-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_goods_proof_v1(p_workspace_id uuid, p_invoice_id uuid, p_to text, p_kind text, p_issuer text, p_reference text, p_paper_on date, p_note text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor uuid := public.command_actor(p_workspace_id, 'issueInvoices', p_refusal => 'you may not record the proofs of an invoice');
  v_invoice public.invoices := public.goods_proof_invoice(p_workspace_id, p_invoice_id);
  v_ways jsonb := public.goods_proof_ways(v_invoice);
  v_way jsonb;
  v_issuer text := btrim(coalesce(p_issuer, ''));
  v_reference text := btrim(coalesce(p_reference, ''));
  v_note text := btrim(coalesce(p_note, ''));
  v_problem text;
begin
  perform public.require_feature(p_workspace_id, 'invoicing');
  if not public.goods_proofs_asked(v_invoice) then
    raise exception 'a cancelled or fully credited invoice takes no proof' using errcode = 'DKQ25', detail = 'closed';
  end if;
  select w into v_way from jsonb_array_elements(v_ways) w
   where w ->> 'to' = p_to or (p_to is null and jsonb_array_length(v_ways) = 1);
  v_problem := case
    when v_way is null then 'way'
    when p_kind is null or not v_way -> 'kinds' ? p_kind then 'kind'
    when char_length(v_issuer) not between 2 and 200 then 'issuer'
    -- a letter of the customer has no number
    when char_length(v_reference) > 100 or (v_reference = '' and p_kind not in ('customer_statement', 'arrival_confirmation')) then 'reference'
    when p_paper_on is null or p_paper_on > public.workspace_today(p_workspace_id) then 'day'
    when char_length(v_note) > 500 then 'note' end;
  if v_problem is not null then
    raise exception 'this paper cannot be recorded: %', v_problem using errcode = 'DKQ25', detail = v_problem;
  end if;
  -- two sends of one paper follow each other
  perform pg_advisory_xact_lock(hashtextextended('goods_proof:' || p_invoice_id::text, 0));
  insert into public.goods_proof_records (workspace_id, invoice_id, country_to, kind, issuer, reference, paper_on, note, recorded_by_member_id, recorded_on)
  select p_workspace_id, p_invoice_id, v_way ->> 'to', p_kind, v_issuer, v_reference, p_paper_on, v_note, v_actor, public.workspace_today(p_workspace_id)
   where not exists (select 1 from public.goods_proof_records r
                      where r.invoice_id = p_invoice_id and r.withdrawn_on is null and r.country_to = v_way ->> 'to' and r.kind = p_kind
                        and r.issuer = v_issuer and r.reference = v_reference and r.paper_on = p_paper_on and r.note = v_note);
  return public.goods_proofs_told(v_invoice);
end
$function$
