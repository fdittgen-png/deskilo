-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.order_contact_suggestions_v1(p_workspace_id uuid, p_subject uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.customer_order_actor(p_workspace_id);
  perform public.standalone_invoice_subject(p_workspace_id, p_subject);
  return coalesce((
    select jsonb_agg(s.e order by s.k1, s.k2, s.k3)
      from (select 0 as k1, case when c.preferred then 0 else 1 end as k2, lower(c.name) || c.id::text as k3,
                   jsonb_build_object('source', 'contact', 'contact_id', c.id, 'name', c.name, 'function', c.function,
                                      'email', c.email, 'phone', c.phone, 'preferred', c.preferred) as e
              from public.customer_contacts c
             where c.workspace_id = p_workspace_id and c.member_id = p_subject and c.retired_at is null
            union all
            -- only the name: the card also says who owns the business and who may be reached now, which is not the
            -- person's to an order
            select 1, 0, l.target_workspace_id::text || lpad(x.pos::text, 6, '0'),
                   jsonb_build_object('source', 'card', 'name', btrim(x.person ->> 'name'))
              from public.billing_party_links l
              join public.public_workspace_cards w on w.workspace_id = l.target_workspace_id and public.public_card_shown(w.workspace_id)
             cross join lateral jsonb_array_elements(case when jsonb_typeof(w.document -> 'contacts') = 'array'
                                                          then w.document -> 'contacts' else '[]'::jsonb end)
                        with ordinality x(person, pos)
             where l.workspace_id = p_workspace_id and l.member_id = p_subject and l.state = 'confirmed'
               and jsonb_typeof(x.person) = 'object' and coalesce(btrim(x.person ->> 'name'), '') <> '') s),
    '[]'::jsonb);
end;
$function$
