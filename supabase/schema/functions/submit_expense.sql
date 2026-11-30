-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.submit_expense(p_workspace_id uuid, p_amount_cents integer, p_category text, p_description text DEFAULT ''::text, p_supply jsonb DEFAULT NULL::jsonb, p_vat jsonb DEFAULT NULL::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_event_id uuid;
  v_supply jsonb := null;
  v_vat jsonb := null;
  v_qty int;
  v_unit int;
  v_name text;
  v_service_id uuid;
  v_cat_id uuid;
  v_cat_text text;
  v_held uuid;
begin
  select * into v_actor from public.members
    where workspace_id = p_workspace_id and user_id = auth.uid() and status = 'active';
  if v_actor.id is null then raise exception 'not an active member'; end if;
  if p_amount_cents <= 0 then raise exception 'amount must be positive'; end if;
  -- #4512: the category is one of the business's own, by the code the caller names; the event keeps its label.
  -- A purchase submitted through here names the category it holds, even one retired since.
  v_held := (select d.category_id from public.purchase_documents d
              where d.id = nullif(current_setting('deskilo.purchase_bridge', true), '')::uuid and d.workspace_id = p_workspace_id);
  select r.category_id, r.snapshot into v_cat_id, v_cat_text
    from public.expense_category_resolve(p_workspace_id, v_held, p_category, v_held) r;
  if p_supply is not null then
    v_qty := (p_supply ->> 'quantity')::int;
    if v_qty is null or v_qty < 1 or v_qty > 9999 then
      raise exception 'supply quantity must be between 1 and 9999';
    end if;
    v_unit := coalesce((p_supply ->> 'unit_price_cents')::int,
                       ceil(p_amount_cents::numeric / v_qty)::int);
    if v_unit < 0 then raise exception 'unit price must not be negative'; end if;
    v_service_id := nullif(p_supply ->> 'service_id', '')::uuid;
    if v_service_id is not null then
      select name into v_name from public.services
        where id = v_service_id and workspace_id = p_workspace_id;
      if v_name is null then raise exception 'unknown service'; end if;
    else
      v_name := trim(coalesce(p_supply ->> 'name', ''));
      if char_length(v_name) between 1 and 80 is not true then
        raise exception 'supply name must be 1–80 characters';
      end if;
    end if;
    v_supply := jsonb_build_object(
      'name', v_name, 'quantity', v_qty, 'unit_price_cents', v_unit,
      'service_id', v_service_id);
  end if;
  -- #2357 — the VAT the expense carried, the share the space deducts and
  -- whether it bought a fixed asset (0413).
  v_vat := public.expense_vat_payload(p_workspace_id, p_vat);
  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (
    p_workspace_id, 'expense', 'submitted', v_actor.id, v_actor.id,
    jsonb_build_object(
      'amount_cents', p_amount_cents,
      'category', v_cat_text,
      'category_id', v_cat_id,
      'note', p_description
    ) || case when v_supply is null then '{}'::jsonb
              else jsonb_build_object('supply', v_supply) end
      || case when v_vat is null then '{}'::jsonb
              else jsonb_build_object('vat', v_vat) end,
    'pending'
  ) returning id into v_event_id;
  return v_event_id;
end;
$function$
