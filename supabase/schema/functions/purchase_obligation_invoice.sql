-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_obligation_invoice(p_ob purchase_obligations)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c public.ledger_entries;
  v_net bigint;
  v_inv jsonb;
begin
  if p_ob.legacy_member_credit_id is null then return null; end if;
  select * into c from public.ledger_entries where id = p_ob.legacy_member_credit_id;
  if c.id is null then return null; end if;
  v_net := c.amount_cents - public.purchase_credit_paid(c.id);
  if v_net <= 0 then return null; end if;
  select jsonb_build_object('id', i.id, 'number', i.number, 'issued_at', i.issued_at,
                            'total_cents', i.total_cents) into v_inv
    from public.invoices i
   where i.workspace_id = p_ob.workspace_id
     and i.member_id = c.member_id
     and i.period = c.period
     and i.voided_at is null
     and i.issued_at >= c.created_at
     and jsonb_typeof(i.lines) = 'array'
     and (select count(*) from jsonb_array_elements(i.lines) x
           where x ->> 'kind' = 'expense'
             and jsonb_typeof(x -> 'amount_cents') = 'number'
             and (x ->> 'amount_cents')::bigint = -v_net)
         >= (select count(*) from public.ledger_entries o
              where o.member_id = c.member_id and o.period = c.period
                and o.kind = 'credit' and o.category = 'expense'
                and o.amount_cents - public.purchase_credit_paid(o.id) = v_net
                and o.created_at <= i.issued_at
                and (o.created_at, o.id) <= (c.created_at, c.id))
   order by i.issued_at, i.id
   limit 1;
  return v_inv;
end;
$function$
