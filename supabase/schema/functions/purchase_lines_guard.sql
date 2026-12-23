-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_lines_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_state text;
  v_open text[] := public.system_column_names() || array['net_cents', 'tax_cents', 'tax_rate_percent',
    'recoverable_tax_cents', 'nonrecoverable_tax_cents', 'is_service'];
begin
  select d.state into v_state from public.purchase_documents d
   where d.id = coalesce(new.purchase_id, old.purchase_id);
  -- No parent left: the document is being deleted with its workspace.
  if v_state is not null and v_state <> 'draft' then
    if tg_op = 'UPDATE' and v_state = 'approved'
       and coalesce(current_setting('deskilo.purchase_tax', true), '') = old.purchase_id::text
       and to_jsonb(old) - v_open = to_jsonb(new) - v_open then
      return new;
    end if;
    perform public.refuse('DKD01', jsonb_build_object('state', v_state), 'the lines of a submitted purchase are frozen');
  end if;
  return coalesce(new, old);
end;
$function$
