CREATE OR REPLACE FUNCTION public.conversation_details(p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('description', c.description, 'announce_only', c.announce_only)
    from public.conversations c
   where c.id = p_conversation_id
     and exists (select 1 from public.conversation_participants p
                   join public.members m on m.id = p.member_id
                  where p.conversation_id = c.id and m.user_id = auth.uid());
$function$
