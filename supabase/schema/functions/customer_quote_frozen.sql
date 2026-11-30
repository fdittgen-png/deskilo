-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_quote_frozen()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'DELETE' and not exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
    return old;
  end if;
  if tg_table_name = 'customer_quote_revisions' then
    if tg_op = 'DELETE' then
      if old.status = 'sent' then
        raise exception 'a sent revision is never deleted' using errcode = 'DKQ05';
      end if;
      return old;
    end if;
    if old.status = 'sent' and (
         (to_jsonb(new) - 'superseded_at' - public.system_column_names())
         is distinct from (to_jsonb(old) - 'superseded_at' - public.system_column_names())) then
      raise exception 'a sent revision cannot be edited: amend the quote' using errcode = 'DKQ05';
    end if;
    return new;
  elsif tg_table_name = 'customer_quotes' then
    if tg_op = 'DELETE' and (old.status <> 'draft' or exists (
         select 1 from public.customer_quote_revisions r
          where r.quote_id = old.id and r.status = 'sent')) then
      raise exception 'a quote that was sent is never deleted' using errcode = 'DKQ05';
    end if;
    return case tg_op when 'DELETE' then old else new end;
  end if;
  raise exception 'a decision or a conversion is never changed' using errcode = 'DKQ05';
end
$function$
