# The reporting engine, checked on 23 December 2026

Against `59b43dadfb`. This branch holds evidence for the issues that link to it and is never merged. All names, amounts and account numbers are invented.

## The code of today (`probes/`)

| File | What it shows | Result |
|---|---|---|
| `engine_probe.dart` | faults E1 to E46 of the engine and the file formats; each line says what was claimed and what was measured | 41 hold |
| `endless_probe.dart` | nine designs, one per run; which of them never end when asserts are off, as in the shipped app | 7 do not end within 6 seconds, 2 are refused |
| `fix_probe.dart`, `endless_fix_probe.dart` | the repairs of the first issue: values that are never markup, columns that go on to the next page, a limit that works in the shipped app | hold, nothing moves |
| `ui/zz_probe_invoice_test.dart` | what an invoice loses when a layout prints it (I1 to I4) | `first_run.out.txt` |
| `ui/zz_probe_designer_test.dart` | the designer, driven through the real page (I5, D1 to D11) | `first_run.out.txt`, `second_run.out.txt` |
| `ui/zz_probe_twin_test.dart` | the preview against the paper (T1 to T7) | `second_run.out.txt` |
| `ui/zz_probe_trading_test.dart`, `ui/zz_probe_statements_test.dart` | what quotes, orders, delivery notes, purchase orders and the other letters leave out (I6, I7) | `trading.out.txt`, `statements.out.txt` |
| `ui/zz_probe_bill_test.dart` | the month's bill with and without an own design (I8) | `bill.out.txt` |
| `ui/zz_probe_fences_test.dart` | which shipped designs hold a loop inside columns | invoice and proforma |

## The prototype (`probes/proto/`)

It was written fast to find out whether the new design holds. Its rules and checks are worth taking over, its lines are not.

| File | What it is |
|---|---|
| `proto_design.dart` | a design as a tree: reads version 1, reads and writes version 2, puts the tags back for filling |
| `proto_bands.dart` | turns a design made of bands into the same tree |
| `proto_picture.dart` | reads back what a page of a PDF draws, with the element each piece belongs to |
| `proto_xml.dart`, `proto_pdf.dart` | copies of the two files of the engine, with ids, marks and the new spacing |
| `design_probe.dart` | the checks P1 to P8 and the times: `design_probe.out.txt`, 8 hold |
| `bands_probe.dart` | all 40 different shipped band designs, turned and printed with full, long and empty data: `bands_probe.out.txt`, 118 of 120 prints say the same words in the same order |
| `ui/zz_probe_picture_test.dart` | the same page drawn by Flutter and by the PDF: `picture.out.txt`, `page_compare.png` (left the PDF, right the screen) |

## Running them

From the root of the repository, after `flutter pub get`:

    dart --packages=.dart_tool/package_config.json <path>/engine_probe.dart

`endless_probe.dart` is compiled first (`dart compile exe`), because the endless documents only show when asserts are off. The files under `ui/` are copied to `test/features/money/` and run with `flutter test`; `zz_probe_picture_test.dart` also wants the `proto_*.dart` files in `test/features/money/zz_proto/` and writes its pictures to `PROBE_OUT`. `bands_probe.dart` reads the file that `zz_probe_export_test.dart` writes.

## Sketches (`sketches/`)

How the new designer is meant to look and behave. Drawn by hand as web pages, no screenshots of a program.
