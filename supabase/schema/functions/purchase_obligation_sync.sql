-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_obligation_sync(p_purchase_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  d public.purchase_documents;
  v_gross bigint;
  v_credit uuid;
begin
  select * into d from public.purchase_documents where id = p_purchase_id;
  if d.id is null or d.kind <> 'member_receipt' or d.state <> 'approved'
     or d.payer_member_id is null then
    return;
  end if;
  select coalesce(sum(l.gross_cents), 0) into v_gross
    from public.purchase_lines l where l.purchase_id = d.id;
  if v_gross <= 0 then return; end if;
  -- The credit approval issued: one row per approved expense event.
  select le.id into v_credit from public.ledger_entries le
   where le.workspace_id = d.workspace_id and le.event_id = d.approved_event_id
     and le.kind = 'credit' and le.category = 'expense'
   order by le.created_at, le.id limit 1;
  insert into public.purchase_obligations
    (workspace_id, purchase_id, creditor_kind, creditor_member_id, amount_cents,
     currency, due_on, legacy_member_credit_id)
  values (d.workspace_id, d.id, 'member', d.payer_member_id, v_gross, d.currency,
          d.due_on, v_credit)
  on conflict (workspace_id, purchase_id, creditor_kind,
               (coalesce(creditor_member_id, creditor_supplier_id)))
  do update set
    legacy_member_credit_id =
      coalesce(public.purchase_obligations.legacy_member_credit_id, excluded.legacy_member_credit_id);
end;
$function$
