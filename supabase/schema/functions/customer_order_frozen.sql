-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_frozen()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'DELETE' and not exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
    return old;
  end if;
  if tg_table_name = 'customer_order_invoicings' then
    raise exception 'an invoicing is never changed' using errcode = 'DKQ05';
  end if;
  if tg_table_name = 'customer_order_revisions' then
    if tg_op = 'DELETE' then
      if old.status = 'confirmed' then
        raise exception 'a confirmed revision is never deleted' using errcode = 'DKQ05';
      end if;
      return old;
    end if;
    if old.status = 'confirmed' and (
         (to_jsonb(new) - 'superseded_at' - public.system_column_names())
         is distinct from (to_jsonb(old) - 'superseded_at' - public.system_column_names())) then
      raise exception 'a confirmed revision cannot be edited: amend the order' using errcode = 'DKQ05';
    end if;
    return new;
  end if;
  if old.status <> 'draft' or exists (
       select 1 from public.customer_order_revisions r where r.order_id = old.id and r.status = 'confirmed') then
    raise exception 'an order that was confirmed is never deleted' using errcode = 'DKQ05';
  end if;
  return old;
end
$function$
