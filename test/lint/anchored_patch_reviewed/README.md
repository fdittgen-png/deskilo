# Reviewed restatements

A migration that defines a function whole after an earlier migration patched it by anchor loses that patch unless the new
body repeats it. `anchored_patch_test.dart` refuses such a pair until somebody has checked it.

Write what you checked into a file of your own here, named after your item, for example `draft-order-currency.txt`:

```
# restates customer_order_json from its snapshot (supabase/schema/functions), which carries the patches of 1248 and 1256;
# the change is the order's ship day (4 lines). pgTAP 853 to 856 run it.
customer_order_json@1258
```

Lines that start with `#` are notes; every other line is one `function@migration`. When the migration is renumbered, change
the number here too. One file per item keeps two migrations in flight from editing the same lines.
