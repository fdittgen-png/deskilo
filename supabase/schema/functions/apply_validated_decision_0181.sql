-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.apply_validated_decision_0181()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_inv uuid; v_perms text[]; v_term jsonb;
begin
  if new.status = old.status or new.status <> 'confirmed' then return new; end if;
  case new.type
    when 'invoice_issue' then
      perform set_config('deskilo.invoice_approved', '1', true);
      v_inv := public.create_invoice(new.workspace_id, (new.payload->>'member_id')::uuid, new.payload->>'period', null,
        coalesce((new.payload->>'detailed')::boolean, false), coalesce(new.payload->>'kind', 'full'),
        coalesce((new.payload->>'allow_zero')::boolean, false), new.payload->>'buyer_reference', new.payload->>'purchase_order');
      perform set_config('deskilo.invoice_approved', '', true);
      update public.events set payload = payload || jsonb_build_object('invoice_id', v_inv) where id = new.id;
    when 'invoice_void' then perform public.void_invoice((new.payload->>'invoice_id')::uuid, new.payload->'goods');
    when 'refund' then
      -- the check locks the credit note, so the sum before and the sum after differ by this payout alone
      perform public.credit_note_refund_check((new.payload->>'invoice_id')::uuid, (new.payload->>'part_cents')::integer,
        (new.payload->>'day')::date, new.payload->>'way');
      v_term := to_jsonb(coalesce((select sum(r.amount_cents) from public.credit_note_refunds r
                                    where r.invoice_id = (new.payload->>'invoice_id')::uuid), 0));
      perform public.credit_note_refund_pay((new.payload->>'invoice_id')::uuid, coalesce(new.payload->>'note', ''),
        (new.payload->>'part_cents')::integer, (new.payload->>'day')::date, new.payload->>'way');
      if exists (select 1 from public.credit_note_refunds m
                  where m.invoice_id = (new.payload->>'invoice_id')::uuid
                    having sum(m.amount_cents) - v_term::text::bigint > (new.payload->>'amount_cents')::bigint) then
        raise exception 'more is to be paid back now than was approved' using errcode = 'DK409';
      end if;
    when 'member_status_change' then
      -- #3858: a scheduled change is the store's to apply
      if not (new.payload ? 'change_id') then
        -- #4008: a member who left comes back as a new member
        if new.payload->>'after' = 'active' then
          perform public.member_return_as_new((new.payload->>'member_id')::uuid);
        end if;
        update public.members set status = new.payload->>'after' where id = (new.payload->>'member_id')::uuid;
      end if;
    when 'subscription_change' then
      if not (new.payload ? 'change_id') then
        v_term := public.member_share_at_once((new.payload->>'member_id')::uuid,
          (new.payload->>'after')::int, new.actor_member_id, new.id);
        update public.events set payload = payload || jsonb_build_object('effective_on', v_term -> 'effective_on')
         where id = new.id;
      end if;
    when 'matrix_change' then
      if new.payload ? 'permission' then
        perform public.apply_role_permission_delta(new.workspace_id, new.payload->>'role',
                  new.payload->>'permission', (new.payload->>'enabled')::boolean);
      else
        select array_agg(x) into v_perms from jsonb_array_elements_text(new.payload->'after') x;
        update public.workspaces set role_permissions = jsonb_set(coalesce(role_permissions, '{}'::jsonb), array[new.payload->>'role'], coalesce(to_jsonb(v_perms), '[]'::jsonb)) where id = new.workspace_id;
      end if;
    else null;
  end case;
  return new;
end $function$
