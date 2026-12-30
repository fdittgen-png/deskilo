-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mark_vat_declaration_submitted(p_declaration_id uuid, p_channel text, p_receipt text DEFAULT ''::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_decl public.vat_declarations;
  v_actor public.members;
  v_sum record;
begin
  select * into v_decl from public.vat_declarations
    where id = p_declaration_id for update;
  if v_decl.id is null then raise exception 'unknown declaration'; end if;
  select * into v_actor from public.members
    where workspace_id = v_decl.workspace_id
      and user_id = auth.uid() and status = 'active';
  if v_actor.id is null or not (v_actor.is_owner or coalesce(v_actor.co_owner, 'none') = 'active') then
    raise exception 'only the owner files VAT declarations';
  end if;
  if v_decl.status = 'filed' then
    raise exception 'declaration already filed';
  end if;
  if coalesce(p_channel, '') not in ('manual', 'export')
     and not (p_channel = 'hmrc_mtd'
              and coalesce(current_setting('deskilo.hmrc_filing', true), '') = p_declaration_id::text) then
    raise exception 'unknown channel: a VAT return is filed by its owner with the tax authority';
  end if;
  if btrim(coalesce(p_receipt, '')) = '' then
    raise exception 'the receipt reference the tax authority gave is required';
  end if;
  if v_decl.status <> 'prepared' then
    raise exception 'prepare the return before filing it';
  end if;
  if public.vat_period_overlaps_filed(v_decl.workspace_id, v_decl.period_start,
                                      v_decl.period_end) then
    raise exception 'this period overlaps a filed return: its changes are declared as corrections of the next period';
  end if;
  select * into v_sum
    from public.vat_return_summary(v_decl.workspace_id, v_decl.period_start,
                                   v_decl.period_end);
  if (v_sum.lines, v_sum.total_net_cents, v_sum.total_vat_cents, v_sum.invoice_count)
     is distinct from
     (v_decl.lines, v_decl.total_net_cents, v_decl.total_vat_cents, v_decl.invoice_count) then
    raise exception 'the period changed since this return was prepared: prepare it again';
  end if;
  perform set_config('deskilo.vat_return_writer', 'file:' || v_decl.id, true);
  insert into public.vat_return_entries
      (workspace_id, declaration_id, direction, invoice_id, tax_point, percent,
       category, credit_note, correction, gross_cents, net_cents)
  select v_decl.workspace_id, v_decl.id, l.direction, l.invoice_id, l.tax_point, l.percent,
         l.category, l.credit_note, l.correction,
         sum(l.gross_cents)::bigint, sum(l.net_cents)::bigint
    from public.vat_return_lines(v_decl.workspace_id, v_decl.period_start,
                                 v_decl.period_end) l
   group by l.direction, l.invoice_id, l.tax_point, l.percent, l.category, l.credit_note,
            l.correction;
  update public.vat_declarations
     set status = 'filed',
         number = case when number = '' then public.next_document_number(workspace_id, 'vat_declaration') else number end,
         submitted_at = public.business_now(v_decl.workspace_id),
         submitted_channel = p_channel,
         submitted_receipt = left(btrim(p_receipt), 500)
   where id = p_declaration_id;
  perform set_config('deskilo.vat_return_writer', '', true);
end;
$function$
