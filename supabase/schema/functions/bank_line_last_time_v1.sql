-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_last_time_v1(p_statement_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
begin
  select workspace_id into v_ws from public.bank_statements where id = p_statement_id;
  perform public.bank_import_actor(v_ws, 'read');
  return coalesce((
    with ended as materialized (
      select l.id, l.amount_cents > 0 as money_in, l.counterparty_iban as iban, l.value_date,
             public.bank_line_text_key(concat_ws(' ', l.counterparty_name, l.remittance)) as key,
             e.direction as ended_as, null::text as kind, e.category_id, e.category, e.created_datetime as at
        from public.bank_line_entries e join public.bank_statement_lines l on l.id = e.line_id
       where e.workspace_id = v_ws and e.undoes_entry_id is null and (e.direction = 'own' or (e.direction = 'income') = (l.amount_cents > 0))
         and not exists (select 1 from public.bank_line_entries u where u.undoes_entry_id = e.id)
      union all
      select l.id, l.amount_cents > 0, l.counterparty_iban, l.value_date,
             public.bank_line_text_key(concat_ws(' ', l.counterparty_name, l.remittance)),
             'set_aside', c.kind, null, '', c.created_datetime
        from public.bank_statement_lines l join public.bank_line_closures c on c.id = l.closure_id
       where l.workspace_id = v_ws and l.state = 'set_aside' and c.kind <> 'returned'
    ), todo as materialized (
      select l.id, l.position, l.amount_cents > 0 as money_in, l.counterparty_iban as iban,
             public.bank_line_text_key(concat_ws(' ', l.counterparty_name, l.remittance)) as key
        from public.bank_statement_lines l
       where l.statement_id = p_statement_id and l.state = 'open' and public.bank_line_status(l) = 'open'
         and public.bank_line_is_unmapped(l)
    )
    select jsonb_agg(jsonb_build_object('line_id', t.id, 'ended_as', b.ended_as, 'set_aside_kind', b.kind,
                       -- a category that was retired since is named and not proposed
                       'category_id', case when c.retired_at is null then b.category_id end, 'category_code', c.code,
                       'category', b.category, 'reason', b.reason, 'day', b.value_date, 'from_line_id', b.id) order by t.position)
      from todo t
      cross join lateral (
        select e.*, case when t.iban <> '' and e.iban = t.iban then 'iban' else 'text' end as reason from ended e
         where e.money_in = t.money_in and ((t.iban <> '' and e.iban = t.iban) or (t.key <> '' and e.key = t.key))
         order by (t.iban <> '' and e.iban = t.iban) desc, e.value_date desc, e.at desc, e.id limit 1) b
      left join public.expense_categories c on c.id = b.category_id), '[]'::jsonb);
end;
$function$
