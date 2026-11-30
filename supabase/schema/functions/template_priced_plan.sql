-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.template_priced_plan(p_tpl workspace_templates, p_workspace_id uuid, p_tree jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_prices jsonb := p_tpl.plan_prices;
  v_out jsonb := '[]'::jsonb;
  v_l jsonb; v_o jsonb; v_d jsonb; v_pl jsonb; v_po jsonb; v_pd jsonb;
  v_offices jsonb; v_desks jsonb;
begin
  if p_tree is null or jsonb_typeof(p_tree) <> 'array' or v_prices = '{}'::jsonb
     or v_prices->>'currency' is distinct from
        (select upper(currency_code) from public.workspaces where id = p_workspace_id) then
    return p_tree;
  end if;
  for v_l in select value from jsonb_array_elements(p_tree) loop
    select value into v_pl from jsonb_array_elements(v_prices->'levels') p
     where p->>'name' = v_l->>'name'
       and (select count(*) from jsonb_array_elements(v_prices->'levels') q where q->>'name' = v_l->>'name') = 1;
    v_offices := '[]'::jsonb;
    for v_o in select value from jsonb_array_elements(coalesce(v_l->'offices', '[]'::jsonb)) loop
      v_po := null;
      if v_pl is not null then
        select value into v_po from jsonb_array_elements(coalesce(v_pl->'offices', '[]'::jsonb)) p
         where public.template_plan_same(v_o, p)
           and (select count(*) from jsonb_array_elements(v_pl->'offices') q where public.template_plan_same(v_o, q)) = 1;
      end if;
      v_desks := '[]'::jsonb;
      for v_d in select value from jsonb_array_elements(coalesce(v_o->'desks', '[]'::jsonb)) loop
        v_pd := null;
        if v_po is not null then
          select value into v_pd from jsonb_array_elements(coalesce(v_po->'desks', '[]'::jsonb)) p
           where public.template_plan_same(v_d, p)
             and (select count(*) from jsonb_array_elements(v_po->'desks') q where public.template_plan_same(v_d, q)) = 1;
        end if;
        v_desks := v_desks || jsonb_build_array(case when v_pd ? 'price_cents'
          then v_d || jsonb_build_object('price_cents', v_pd->'price_cents') else v_d end);
      end loop;
      v_o := (v_o - 'desks') || jsonb_build_object('desks', v_desks);
      v_offices := v_offices || jsonb_build_array(case when v_po ? 'price_cents'
        then v_o || jsonb_build_object('price_cents', v_po->'price_cents') else v_o end);
    end loop;
    v_l := (v_l - 'offices') || jsonb_build_object('offices', v_offices);
    v_out := v_out || jsonb_build_array(case when v_pl ? 'price_cents'
      then v_l || jsonb_build_object('price_cents', v_pl->'price_cents') else v_l end);
  end loop;
  return v_out;
end;
$function$
