-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reconcile_workspace(p_workspace_id uuid)
 RETURNS TABLE("check" text, subject uuid, detail text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.has_permission(p_workspace_id, 'viewFinances') then
    raise exception 'only someone who may see the finances may reconcile them';
  end if;

  return query
  -- The credit does not say what the match says was paid.
  select 'match_credit_amount'::text, m.id,
         format('match paid %s, invoice total %s, ledger credit %s (%s)',
                m.paid_cents, i.total_cents, l.amount_cents, m.resolution)
    from public.invoice_matches m
    join public.ledger_entries l on l.id = m.credit_ledger_id
    join public.invoices i on i.id = m.invoice_id
   where m.workspace_id = p_workspace_id
     and l.amount_cents <> case m.resolution
                             when 'over_credit_note' then m.paid_cents - i.total_cents
                             else m.paid_cents
                           end

  union all
  -- An additional payment against an invoice, and the ledger row it
  -- claims to be. There is no `on delete set null` here to hide a
  -- dangling pointer, so both halves can actually go wrong.
  select 'extra_payment_unbacked'::text, p.id,
         case when p.payment_ledger_id is null
              then format('additional payment of %s on invoice %s has no ledger row',
                          p.amount_cents, i.number)
              else format('the parts of its payment add up to %s, its ledger row says %s',
                          public.payment_used_cents(p.payment_ledger_id), l.amount_cents) end
    from public.invoice_match_payments p
    join public.invoices i on i.id = p.invoice_id
    left join public.ledger_entries l on l.id = p.payment_ledger_id
   where p.workspace_id = p_workspace_id
     and (p.payment_ledger_id is null
          or public.payment_used_cents(p.payment_ledger_id) > l.amount_cents)

  union all
  -- Money the provider says it took that the ledger never heard about.
  select 'captured_payment_uncredited'::text, pi.id,
         format('%s intent %s captured %s for %s, %s',
                pi.provider, pi.reference, pi.amount_cents, pi.period,
                case when pi.ledger_entry_id is null
                     then 'no ledger credit is associated with it'
                     else 'its associated ledger credit does not match it' end)
    from public.payment_intents pi
   where pi.workspace_id = p_workspace_id
     and pi.status = 'captured'
     and not exists (
       select 1 from public.ledger_entries l
        where l.id = pi.ledger_entry_id
          and l.workspace_id = pi.workspace_id
          and l.member_id = pi.member_id
          and l.kind = 'credit' and l.category = 'payment'
          and l.amount_cents = pi.amount_cents
          and l.period = pi.period)

  union all
  select 'ledger_crosses_workspaces'::text, l.id,
         format('ledger entry in %s posted to a member of %s',
                l.workspace_id, mm.workspace_id)
    from public.ledger_entries l
    join public.members mm on mm.id = l.member_id
   where l.workspace_id = p_workspace_id and mm.workspace_id <> l.workspace_id

  union all
  select 'invoice_crosses_workspaces'::text, i.id,
         format('invoice %s in %s issued to a member of %s',
                i.number, i.workspace_id, mm.workspace_id)
    from public.invoices i
    join public.members mm on mm.id = i.member_id
   where i.workspace_id = p_workspace_id and mm.workspace_id <> i.workspace_id

  union all
  select 'match_crosses_workspaces'::text, m.id,
         format('match in %s against an invoice of %s', m.workspace_id, i.workspace_id)
    from public.invoice_matches m
    join public.invoices i on i.id = m.invoice_id
   where m.workspace_id = p_workspace_id and i.workspace_id <> m.workspace_id;
end;
$function$
