-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_type_set(p_workspace_id uuid, p_order customer_orders, p_header jsonb, p_lines jsonb)
 RETURNS customer_orders
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_type text := p_order.order_type;
  v_returns uuid := p_order.returns_order_id;
  v_project uuid := p_order.project_id;
  v_o public.customer_orders := p_order;
  v_changed boolean;
begin
  if p_header is not null and jsonb_typeof(p_header) = 'object' then
    if p_header ? 'order_type' then
      -- the kind is sent whole: what it does not name, it names none of
      v_type := coalesce(p_header ->> 'order_type', 'sales');
      v_returns := (p_header ->> 'returns_order_id')::uuid;
      v_project := (p_header ->> 'project_id')::uuid;
    else
      if p_header ? 'returns_order_id' then v_returns := (p_header ->> 'returns_order_id')::uuid; end if;
      if p_header ? 'project_id' then v_project := (p_header ->> 'project_id')::uuid; end if;
    end if;
  end if;
  if (v_type = 'return') <> (v_returns is not null) then
    raise exception 'a return order, and only a return order, names the order returned'
      using errcode = 'DKQ06', detail = 'returns_order_id';
  end if;
  if (v_type = 'project') <> (v_project is not null) then
    raise exception 'a project order, and only a project order, names its project'
      using errcode = 'DKQ06', detail = 'project_id';
  end if;
  v_changed := (v_type, v_returns, v_project) is distinct from (p_order.order_type, p_order.returns_order_id, p_order.project_id);
  if v_changed then
    if exists (select 1 from public.customer_order_revisions r where r.order_id = p_order.id and r.status = 'confirmed') then
      raise exception 'an order keeps its kind once it was confirmed' using errcode = 'DKQ03', detail = 'order_type';
    end if;
    if v_type = 'project' then
      if public.feature_effective(p_workspace_id, 'standaloneInvoicing') is not true then
        raise exception 'a project order needs the project book' using errcode = 'DKQ06', detail = 'order_type';
      end if;
      if not exists (select 1 from public.freelance_projects p where p.workspace_id = p_workspace_id and p.id = v_project) then
        raise exception 'unknown project' using errcode = 'DKQ06', detail = 'project_id';
      end if;
    end if;
  end if;
  -- the return is checked before the kind is written: an order the business does not hold is refused by the rule
  -- (DKQ06), never by the foreign key
  v_o.order_type := v_type;
  v_o.returns_order_id := v_returns;
  v_o.project_id := v_project;
  if v_type = 'return' then
    perform public.customer_order_return_check(p_workspace_id, v_o, p_lines);
  end if;
  if v_changed then
    update public.customer_orders
       set order_type = v_type, returns_order_id = v_returns, project_id = v_project
     where id = p_order.id returning * into v_o;
  end if;
  return v_o;
end;
$function$
