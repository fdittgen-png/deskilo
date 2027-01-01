# What the service me-api can be asked

`operations.txt` has one line for each operation: its name, its address, its fields, the function of the database it asks, the
kind of data it is for certified apps, and what they are answered. The columns are named in its first two lines. The reasons
stand in `docs/decisions/0057-me-is-a-service.md`.

To add an operation, write its line and run `dart run tool/build_me_contract.dart`: it writes what the service
(`supabase/functions/me-api/operations.g.ts`) and the app (`lib/core/me_api/me_operations.g.dart`) read.

A released app keeps its answers: an operation, an address or a field is never taken away or made narrower, and a new field of
an old operation is never a must. `test/tool/me_contract_test.dart` says so, and names a function the database does not have.
