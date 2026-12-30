// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the Demo till's one door to the money domain: the vocabulary its ports speak (the till's receipts, the
// counter's book and its offline sales, the cash drawer and its day close), and nothing else. Every file of the Demo till imports the money domain through
// here (test/lint/layering_test.dart), and each file exported counts once against the Demo's imports into money.
export 'package:deskilo/features/money/domain/counter_book.dart';
export 'package:deskilo/features/money/domain/counter_hanging.dart';
export 'package:deskilo/features/money/domain/counter_receipt_document.dart'
    show CounterReceiptDocument;
export 'package:deskilo/features/money/domain/counter_till.dart';
export 'package:deskilo/features/money/domain/till_day.dart';
export 'package:deskilo/features/money/domain/till_drawer.dart';
export 'package:deskilo/features/money/domain/till_drawer_rules.dart';
export 'package:deskilo/features/money/domain/till_offline.dart';
export 'package:deskilo/features/money/domain/till_second_person.dart';
