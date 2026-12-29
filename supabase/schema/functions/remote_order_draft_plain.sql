-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_order_draft_plain(p_sales_order_id uuid)
 RETURNS customer_order_revisions
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_rev public.customer_order_revisions;
begin
  select * into v_rev from public.customer_order_revisions r where r.order_id = p_sales_order_id and r.status = 'draft' for update;
  if jsonb_path_exists(v_rev.lines, '$[*] ? (@.charge.auto == true)') then
    update public.customer_order_revisions r set lines = (select coalesce(jsonb_agg(e order by i), '[]') from jsonb_array_elements(v_rev.lines) with ordinality x(e, i)
                                                           where (e #>> '{charge,auto}')::boolean is not true)
     where r.id = v_rev.id returning * into v_rev;
  end if;
  return v_rev;
end;
$function$
