CREATE OR REPLACE FUNCTION public.number_sequence_defaults(p_journal text)
 RETURNS TABLE(prefix text, date_part text, reset text)
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case p_journal when 'invoice' then 'INV-' when 'credit_note' then 'CN-'
                        when 'vat_declaration' then 'DECL-' when 'member' then 'M-'
                        when 'payment' then 'PAY-' when 'quote' then 'QUO-' else '' end,
         case p_journal when 'member' then 'none' else 'year' end,
         case p_journal when 'member' then 'never' else 'yearly' end;
$function$
