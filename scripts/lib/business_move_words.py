# SPDX-License-Identifier: AGPL-3.0-or-later
"""The words of the sheet for the owner (business_move_sheet.py) in the languages a business has its documents in. A kind of document
without a word here stands on the sheet under its own name."""

WORDS = {
    'en': {
        'server': 'Server', 'old': 'old server', 'new': 'new server', 'day': 'Day', 'copy': 'Copy', 'last': 'the last copy', 'trial': 'a test',
        'test_room': 'Test room', 'counts': 'How many', 'money': 'Amounts', 'numbers': 'Last numbers',
        'people': 'People', 'bookings': 'Bookings', 'invoices': 'Invoices', 'payments': 'Payments', 'goods': 'Goods and services',
        'books': 'Other entries in the books', 'files': 'Files', 'rest': 'Everything else', 'missing': 'not in this copy',
        'money.books': 'Balance of the books (charges less credits)', 'money.stock': 'Value of the stock', 'uncosted': 'Goods without a known cost',
        'money.open': 'Open amounts of customers', 'money.refund': 'To be paid back to customers',
        'invoice': 'Invoice', 'credit_note': 'Credit note', 'payment': 'Payment', 'quote': 'Quote', 'order': 'Order', 'purchase_order': 'Purchase order',
        'receipt': 'Till receipt', 'day_close': 'Day close of the till', 'vat_declaration': 'VAT declaration',
        'note': 'Compare this page with the one of the other server: only server and day may differ.\n'
                'Rows that belong to one person, such as favourites, wait for that person and are not counted.',
        'differ': 'line(s) differ from the old server. They begin with an exclamation mark.', 'thousands': ',', 'decimals': '.',
    },
    'de': {
        'server': 'Server', 'old': 'alter Server', 'new': 'neuer Server', 'day': 'Tag', 'copy': 'Kopie', 'last': 'die letzte Kopie', 'trial': 'eine Probe',
        'test_room': 'Testraum', 'counts': 'Anzahl', 'money': 'Beträge', 'numbers': 'Letzte Nummern',
        'people': 'Personen', 'bookings': 'Buchungen von Plätzen und Kursen', 'invoices': 'Rechnungen', 'payments': 'Zahlungen', 'goods': 'Waren und Leistungen',
        'books': 'Weitere Einträge in den Büchern', 'files': 'Dateien', 'rest': 'Alles andere', 'missing': 'nicht in dieser Kopie',
        'money.books': 'Saldo der Bücher (Belastungen minus Gutschriften)', 'money.stock': 'Wert des Lagers', 'uncosted': 'Waren ohne bekannten Einstandspreis',
        'money.open': 'Offene Beträge von Kunden', 'money.refund': 'An Kunden zurückzuzahlen',
        'invoice': 'Rechnung', 'credit_note': 'Gutschrift', 'payment': 'Zahlung', 'quote': 'Angebot', 'order': 'Auftrag', 'purchase_order': 'Bestellung',
        'receipt': 'Kassenbon', 'day_close': 'Tagesabschluss der Kasse', 'vat_declaration': 'Umsatzsteuererklärung',
        'note': 'Vergleichen Sie diese Seite mit der des anderen Servers: Nur Server und Tag dürfen sich unterscheiden.\n'
                'Zeilen, die einer Person gehören, etwa Favoriten, warten auf diese Person und sind nicht gezählt.',
        'differ': 'Zeile(n) weichen vom alten Server ab. Sie beginnen mit einem Ausrufezeichen.', 'thousands': '.', 'decimals': ',',
    },
    'fr': {
        'server': 'Serveur', 'old': 'ancien serveur', 'new': 'nouveau serveur', 'day': 'Jour', 'copy': 'Copie', 'last': 'la dernière copie', 'trial': 'un essai',
        'test_room': 'Espace de test', 'counts': 'Combien', 'money': 'Montants', 'numbers': 'Derniers numéros',
        'people': 'Personnes', 'bookings': 'Réservations', 'invoices': 'Factures', 'payments': 'Paiements', 'goods': 'Articles et services',
        'books': 'Autres écritures dans les comptes', 'files': 'Fichiers', 'rest': 'Tout le reste', 'missing': 'pas dans cette copie',
        'money.books': 'Solde des comptes (débits moins crédits)', 'money.stock': 'Valeur du stock', 'uncosted': 'Articles sans coût connu',
        'money.open': 'Montants dus par les clients', 'money.refund': 'À rembourser aux clients',
        'invoice': 'Facture', 'credit_note': 'Avoir', 'payment': 'Paiement', 'quote': 'Devis', 'order': 'Commande client', 'purchase_order': 'Commande fournisseur',
        'receipt': 'Ticket de caisse', 'day_close': 'Clôture de caisse du jour', 'vat_declaration': 'Déclaration de TVA',
        'note': "Comparez cette page avec celle de l'autre serveur : seuls le serveur et le jour peuvent différer.\n"
                'Les lignes qui appartiennent à une personne, comme les favoris, attendent cette personne et ne sont pas comptées.',
        'differ': "ligne(s) diffèrent de l'ancien serveur. Elles commencent par un point d'exclamation.", 'thousands': ' ', 'decimals': ',',
    },
    'es': {
        'server': 'Servidor', 'old': 'servidor antiguo', 'new': 'servidor nuevo', 'day': 'Día', 'copy': 'Copia', 'last': 'la última copia', 'trial': 'una prueba',
        'test_room': 'Espacio de prueba', 'counts': 'Cuántos', 'money': 'Importes', 'numbers': 'Últimos números',
        'people': 'Personas', 'bookings': 'Reservas', 'invoices': 'Facturas', 'payments': 'Pagos', 'goods': 'Artículos y servicios',
        'books': 'Otros apuntes en los libros', 'files': 'Archivos', 'rest': 'Todo lo demás', 'missing': 'no está en esta copia',
        'money.books': 'Saldo de los libros (cargos menos abonos)', 'money.stock': 'Valor de las existencias', 'uncosted': 'Artículos sin coste conocido',
        'money.open': 'Importes pendientes de clientes', 'money.refund': 'A devolver a clientes',
        'invoice': 'Factura', 'credit_note': 'Factura rectificativa', 'payment': 'Pago', 'quote': 'Presupuesto', 'order': 'Pedido de cliente',
        'purchase_order': 'Pedido a proveedor', 'receipt': 'Tique de caja', 'day_close': 'Cierre diario de caja', 'vat_declaration': 'Declaración de IVA',
        'note': 'Compare esta página con la del otro servidor: solo pueden diferir el servidor y el día.\n'
                'Las filas que pertenecen a una persona, como los favoritos, esperan a esa persona y no se cuentan.',
        'differ': 'línea(s) difieren del servidor antiguo. Empiezan con un signo de exclamación.', 'thousands': '.', 'decimals': ',',
    },
    'it': {
        'server': 'Server', 'old': 'vecchio server', 'new': 'nuovo server', 'day': 'Giorno', 'copy': 'Copia', 'last': "l'ultima copia", 'trial': 'una prova',
        'test_room': 'Spazio di prova', 'counts': 'Quanti', 'money': 'Importi', 'numbers': 'Ultimi numeri',
        'people': 'Persone', 'bookings': 'Prenotazioni', 'invoices': 'Fatture', 'payments': 'Pagamenti', 'goods': 'Articoli e servizi',
        'books': 'Altre registrazioni nei libri', 'files': 'File', 'rest': 'Tutto il resto', 'missing': 'non in questa copia',
        'money.books': 'Saldo dei libri (addebiti meno accrediti)', 'money.stock': 'Valore delle scorte', 'uncosted': 'Articoli senza costo noto',
        'money.open': 'Importi aperti dei clienti', 'money.refund': 'Da rimborsare ai clienti',
        'invoice': 'Fattura', 'credit_note': 'Nota di credito', 'payment': 'Pagamento', 'quote': 'Preventivo', 'order': 'Ordine cliente',
        'purchase_order': 'Ordine a fornitore', 'receipt': 'Scontrino di cassa', 'day_close': 'Chiusura giornaliera di cassa', 'vat_declaration': 'Dichiarazione IVA',
        'note': "Confronti questa pagina con quella dell'altro server: solo server e giorno possono essere diversi.\n"
                'Le righe che appartengono a una persona, come i preferiti, aspettano quella persona e non sono contate.',
        'differ': 'riga/righe diverse dal vecchio server. Iniziano con un punto esclamativo.', 'thousands': '.', 'decimals': ',',
    },
}


def words(language):
    """The words of [language], else the English ones."""
    return WORDS.get(language, WORDS['en'])
