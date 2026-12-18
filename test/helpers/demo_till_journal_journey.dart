// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4371 C3 -- the French till journal in the reference business, through the app's providers on a Demo scope of its
// own: last month's counter (opened, three sales, closed) and its day close are closed as a month, once; the month's
// archive verifies with the business's public key alone; an archive with one sale changed does not.
import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:deskilo/core/demo/data/demo_till_journal.dart';
import 'package:deskilo/features/money/domain/till_journal_archive.dart';
import 'package:deskilo/features/money/providers/till_journal_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';

import 'demo_outbox_journeys.dart' show withDemoSession;

Future<bool> tillJournalJourney() =>
    withDemoSession((fixture, outbox, c) async {
      c.listen(currentWorkspaceProvider, (_, _) {});
      await c.read(currentWorkspaceProvider.future);
      final port = c.read(tillJournalPortProvider);
      final today = fixture.seededAt;
      final lastMonth = TillPeriodKind.month.periodOf(
        DateTime(today.year, today.month - 1),
      );
      final thisMonth = TillPeriodKind.month.periodOf(today);
      final early = await port
          .closePeriod(
            'ws-1',
            requestId: 'scenario-journal-early',
            kind: TillPeriodKind.month,
            period: thisMonth,
          )
          .then<bool>((_) => false, onError: (Object _) => true);
      final close = await port.closePeriod(
        'ws-1',
        requestId: 'scenario-journal-close',
        kind: TillPeriodKind.month,
        period: lastMonth,
      );
      final again = await port.closePeriod(
        'ws-1',
        requestId: 'scenario-journal-again',
        kind: TillPeriodKind.month,
        period: lastMonth,
      );
      final bytes = (await port.archive('ws-1', close.entryId)).toBytes();
      final check = verifyTillJournalArchive(bytes);
      // one sale changed inside the kept archive: the chain no longer holds
      final zip = ZipDecoder().decodeBytes(bytes);
      final forged = Archive();
      for (final f in zip.files) {
        final content = f.name == tillJournalArchiveJournal
            ? utf8.encode(utf8.decode(f.content).replaceFirst('1290', '1190'))
            : f.content;
        forged.addFile(ArchiveFile(f.name, content.length, content));
      }
      final tampered = verifyTillJournalArchive(ZipEncoder().encode(forged));
      return early &&
          again.entryId == close.entryId &&
          check.verified &&
          check.signed &&
          check.evidence.holds &&
          check.entries.length == 7 &&
          check.period == lastMonth &&
          !tampered.verified &&
          !tampered.evidence.holds &&
          DemoTillJournal.publicKey.isNotEmpty;
    });
