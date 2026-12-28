// SPDX-License-Identifier: AGPL-3.0-or-later
//
// tool/einvoice/validate.sh: a server that does not answer leaves out the
// samples that need it and no other, and the run says what it did not
// validate. The script runs for real, on a PATH that holds nothing but the
// stand-ins below and the plain shell tools: no network, no Java.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _script = 'tool/einvoice/validate.sh';
const _poland = 'Poland, FA(3)';
const _polishServer = 'crd.gov.pl';

/// The day the stand-in for date calls today: its number since 1970, and as a date.
const _today = 20450;
const _todayText = '2025-12-28';

/// The plain tools the script may use, linked from the machine.
const _plainTools = [
  'awk', 'basename', 'bash', 'cat', 'cp', 'cut', 'dirname', 'env', 'grep', //
  'head', 'mkdir', 'mv', 'rm', 'sed', 'sleep', 'sort', 'tail', 'tee',
];

/// Writes the address it is asked for to the calls. A host in SILENT does not
/// answer, one in GONE has no such file, one in CHANGED sends other bytes.
const _curl = r'''
out=""; url=""
while [ $# -gt 0 ]; do
  case "$1" in
    -o) out=$2; shift ;;
    http*) url=$1 ;;
  esac
  shift
done
echo "$url" >> "$STATE/calls"
host=${url#*://}; host=${host%%/*}
case " $SILENT " in *" $host "*|*" all "*) echo partial > "$out"; printf 000; exit 28 ;; esac
case "$GONE" in "") ;; *) case "$url" in *"$GONE"*) printf 404; exit 22 ;; esac ;; esac
case " $CHANGED " in *" $host "*) echo corrupted > "$out" ;; *) echo "bytes of $url" > "$out" ;; esac
printf 200
''';

/// Answers the digest the script pins for a file, unless its bytes are corrupted.
const _sha256sum = r'''
name=$(basename "$1")
if grep -q corrupted "$1"; then sha=0000
elif grep -q "^$name " "$STATE/pins"; then sha=$(grep "^$name " "$STATE/pins" | cut -d' ' -f2)
else sha=$name; fi
echo "$sha  $1"
''';

/// KoSIT and Mustang: accept every sample but the one in REJECT, and refuse
/// the broken ones by the rule each of them breaks.
const _java = r'''
case "$*" in
  *mustang.jar*)
    sample=$(basename "$(echo "$*" | sed 's/.*--source //')")
    case "$sample" in
      refused-factur-x.pdf) echo '<message>[BR-CO-14]</message><summary status="invalid"/>' ;;
      refused-factur-x-buyer.pdf) echo 'ID BR-FR-12]' >&2; echo '<summary status="valid"/>' ;;
      "$REJECT") echo '<summary status="invalid"/>' ;;
      *) echo '<summary status="valid"/>' ;;
    esac ;;
  *)
    sample=$(basename "$(echo "$*" | sed 's/.* //')")
    reports=$(echo "$*" | sed 's/.* -o \([^ ]*\) .*/\1/')
    case "$sample" in
      refused-*)
        echo '<rep:message id="BR-CO-14" level="error">' > "$reports/$(basename "$sample" .xml)-report.xml"
        echo 'Acceptable:  0'; exit 1 ;;
      "$REJECT") echo 'Acceptable:  0'; exit 1 ;;
      *) echo 'Acceptable:  1' ;;
    esac ;;
esac
''';

/// The schemas: the same, by the element each broken sample gets wrong.
const _xmllint = r'''
schema=$(basename "$3"); sample=$(basename "$4")
[ -f "$3" ] || { echo "no schema $3" >&2; exit 5; }
case "$sample $schema" in
  refused-fatturapa.xml*) echo 'element Imposta: not valid' >&2; exit 3 ;;
  refused-ksef-fa3.xml*) echo 'element P_14_1: not valid' >&2; exit 3 ;;
  "fatturapa-associations.xml fpr12.xsd") echo 'the value RF21 is not in the list' >&2; exit 3 ;;
  "$REJECT "*) echo 'not valid' >&2; exit 3 ;;
esac
''';

/// Makes the directory an archive would be unpacked into.
const _unzip = r'mkdir -p "$4"';

late Directory _tmp;

/// The path of [name] on this machine.
String _which(String name) => [
  for (final dir in ['/usr/bin', '/bin'])
    if (File('$dir/$name').existsSync()) '$dir/$name',
].first;

/// Puts an executable [name] with [body] on the PATH of the script.
void _standIn(String name, String body) {
  final file = File('${_tmp.path}/bin/$name')
    ..createSync(recursive: true)
    ..writeAsStringSync('#!${_which('bash')}\n$body\n');
  Process.runSync('chmod', ['+x', file.path]);
}

/// The files the script downloads: name, address variable and pinned digest.
Map<String, String> _pins() => {
  for (final m in RegExp(
    r'^fetch "[^"]+" "\$work/dl/([^"]+)" ([0-9a-f]{64})$',
    multiLine: true,
  ).allMatches(File(_script).readAsStringSync()))
    m.group(1)!: m.group(2)!,
};

/// The addresses that were asked, in order.
List<String> _calls() {
  final calls = File('${_tmp.path}/calls');
  return calls.existsSync() ? calls.readAsLinesSync() : [];
}

/// How often [host] was asked.
int _asked(String host) =>
    _calls().where((url) => Uri.parse(url).host == host).length;

/// The directory the workflow keeps in its cache.
Directory get _cache => Directory('${_tmp.path}/cache');

/// Where the daily run keeps the last day of each country.
File get _days => File('${_tmp.path}/days/days');

/// The summary the workflow shows for the run.
String _summary() => File('${_tmp.path}/work/summary.md').readAsStringSync();

/// The row of [name] in the table of the countries.
String _row(String name) =>
    _summary().split('\n').singleWhere((l) => l.startsWith('| $name |'));

/// Runs the script; [days] as the daily run on master does.
ProcessResult _validate({
  String silent = '',
  String gone = '',
  String changed = '',
  String reject = '',
  bool days = false,
}) {
  final work = Directory('${_tmp.path}/work');
  if (work.existsSync()) work.deleteSync(recursive: true);
  return Process.runSync(
    _which('bash'),
    [_script, '${_tmp.path}/samples', work.path],
    environment: {
      'PATH': '${_tmp.path}/bin',
      'STATE': _tmp.path,
      'SILENT': silent,
      'GONE': gone,
      'CHANGED': changed,
      'REJECT': reject,
      'EINVOICE_DL_CACHE': _cache.path,
      'EINVOICE_RETRY_PAUSE_SECONDS': '0',
      'GITHUB_OUTPUT': '${_tmp.path}/output',
      if (days) 'EINVOICE_DAYS': _days.path,
    },
    includeParentEnvironment: false,
  );
}

/// The lines of [result] that GitHub shows as a [kind] of annotation.
List<String> _annotations(ProcessResult result, String kind) =>
    '${result.stdout}${result.stderr}'
        .split('\n')
        .where((line) => line.startsWith('::$kind'))
        .toList();

void main() {
  setUp(() {
    _tmp = Directory.systemTemp.createTempSync('einvoice_validate');
    Directory('${_tmp.path}/bin').createSync();
    for (final tool in _plainTools) {
      Link('${_tmp.path}/bin/$tool').createSync(_which(tool));
    }
    _standIn('curl', _curl);
    _standIn('sha256sum', _sha256sum);
    _standIn('java', _java);
    _standIn('xmllint', _xmllint);
    _standIn('unzip', _unzip);
    _standIn('date', '''
case "\$*" in
  "-u +%s") echo ${_today * 86400 + 3600} ;;
  "-u +%F") echo $_todayText ;;
  *) exec ${_which('date')} "\$@" ;;
esac''');
    File('${_tmp.path}/pins').writeAsStringSync(
      _pins().entries.map((e) => '${e.key} ${e.value}\n').join(),
    );
  });
  tearDown(() => _tmp.deleteSync(recursive: true));

  test('a server that does not answer skips only its own samples', () {
    final result = _validate(silent: _polishServer);
    expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
    expect(_summary(), contains('| xrechnung.xml | KoSIT 1.6.3, XRechnung 3.0.2 | accepted |'));
    expect(_summary(), contains('| factur-x.pdf | Mustang 2.26.0 (PDF/A-3, Factur-X EN 16931) | valid |'));
    expect(_summary(), contains('| fatturapa.xml | SdI schema FPR12 1.2.3 (an invoice) | valid |'));
    expect(_summary(), contains('| ksef-fa3.xml | KSeF schema FA(3) 1-0E | not validated |'));
    expect(_row(_poland), contains('$_polishServer did not answer'));
    expect(_row('Germany, XRechnung'), endsWith('| 0 | 0 |  |'));
    expect(_asked(_polishServer), 2, reason: 'two attempts for all four files');
  });

  test('a green run with a gap says so in its title and in one notice', () {
    final result = _validate(silent: _polishServer);
    expect(
      _summary().split('\n').first,
      '## E-invoice validators: not validated: $_poland',
    );
    final notices = _annotations(result, 'notice');
    expect(notices, hasLength(1));
    // a comma or a colon in the title would end it
    expect(notices.single, startsWith('::notice title=Not validated%3A Poland%2C FA(3)::'));
    expect(notices.single, contains('$_polishServer did not answer'));
  });

  test('when every server answers, every format is validated', () {
    final result = _validate();
    expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
    expect(
      _summary().split('\n').first,
      '## E-invoice validators: every format was validated',
    );
    expect(_annotations(result, 'notice'), isEmpty);
    expect(_calls(), hasLength(_pins().length), reason: 'each file once');
    expect(_summary(), contains('/13775/schemat.xsd | loaded on $_todayText, in this run |'));
    expect(_summary(), isNot(contains('A country without a name')));
  });

  test('a file two formats share leaves out both, and no third', () {
    final result = _validate(silent: 'www.w3.org');
    expect(result.exitCode, 0);
    expect(_row('Italy, FatturaPA'), contains('www.w3.org did not answer'));
    expect(_row(_poland), endsWith('| 0 | 0 |  |'));
    expect(_row('France, Factur-X'), endsWith('| 0 | 0 |  |'));
  });

  test('nothing answers: nothing was validated, and the run is red', () {
    final result = _validate(silent: 'all');
    expect(result.exitCode, 1);
    expect(
      _summary().split('\n').first,
      '## E-invoice validators: nothing was validated',
    );
    expect(_annotations(result, 'error').single, contains('nothing was validated'));
    for (final host in _calls().map((url) => Uri.parse(url).host).toSet()) {
      expect(_asked(host), 2, reason: host);
    }
  });

  test('a wrong sample is rejected, also beside a server that is silent', () {
    final result = _validate(silent: _polishServer, reject: 'xrechnung.xml');
    expect(result.exitCode, 1);
    expect(_summary(), contains('| xrechnung.xml | KoSIT 1.6.3, XRechnung 3.0.2 | REJECTED |'));
    expect(
      _summary().split('\n').first,
      '## E-invoice validators: rejected: Germany, XRechnung; not validated: $_poland',
    );
  });

  for (final sample in ['factur-x.pdf', 'fatturapa.xml', 'ksef-fa3.xml']) {
    test('$sample is red when its validator rejects it', () {
      expect(_validate(reject: sample).exitCode, 1);
    });
  }

  test('a file whose checksum is wrong is red', () {
    final result = _validate(changed: _polishServer);
    expect(result.exitCode, 1);
    expect(_annotations(result, 'error').single, contains('changed: sha256'));
  });

  test('a file the server no longer has does not stop its other files', () {
    final result = _validate(gone: 'validator-configuration-bis');
    expect(result.exitCode, 0);
    expect(_row('Peppol countries, Peppol BIS'), contains('no longer has the file'));
    expect(_row('Germany, XRechnung'), endsWith('| 0 | 0 |  |'));
  });

  test('without xmllint only the formats of a schema are left out', () {
    File('${_tmp.path}/bin/xmllint').deleteSync();
    final result = _validate();
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(_row(_poland), contains('xmllint is not installed'));
    expect(_row('Italy, FatturaPA'), contains('xmllint is not installed'));
    expect(_row('France, Factur-X'), endsWith('| 0 | 0 |  |'));
  });

  group('the cache', () {
    test('keeps what was loaded although one server was silent', () {
      _validate(silent: _polishServer);
      expect(
        _cache.listSync().map((f) => f.uri.pathSegments.last).toSet(),
        _pins().entries
            .where((e) => !{'fa3.xsd', 'sd.xsd', 'et.xsd', 'kk.xsd'}.contains(e.key))
            .map((e) => e.value)
            .toSet(),
      );
      expect(File('${_tmp.path}/output').readAsStringSync(), contains('new_files=true'));
    });

    test('a file from the cache validates while its server is silent', () {
      _validate();
      File('${_tmp.path}/calls').deleteSync();
      File('${_tmp.path}/output').deleteSync();
      for (final file in _cache.listSync().cast<File>()) {
        file.setLastModifiedSync(DateTime.utc(2025, 11, 5, 12));
      }
      final result = _validate(silent: 'all');
      expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
      expect(_calls(), isEmpty);
      expect(_row(_poland), endsWith('| 0 | 0 |  |'));
      expect(
        _summary(),
        contains('/13775/schemat.xsd | from the cache, loaded on 2025-11-05 |'),
      );
      expect(File('${_tmp.path}/output').existsSync(), isFalse,
          reason: 'nothing new to save');
    });
  });

  group('the last day of each country', () {
    /// Writes that Poland was last validated [ago] days before today.
    void polandValidated(int ago) => _days
      ..createSync(recursive: true)
      ..writeAsStringSync('$_poland\t${_today - ago}\t2025-12-01\n');

    test('without a history the count starts today and the run is green', () {
      expect(_validate(silent: _polishServer, days: true).exitCode, 0);
      expect(_days.readAsStringSync(), contains('$_poland\t$_today\t$_todayText'));
    });

    test('six days without a validation are green and still counted', () {
      polandValidated(6);
      expect(_validate(silent: _polishServer, days: true).exitCode, 0);
      expect(_days.readAsStringSync(), contains('$_poland\t${_today - 6}\t'));
    });

    test('seven days without a validation are red, and name the country', () {
      polandValidated(7);
      final result = _validate(silent: _polishServer, days: true);
      expect(result.exitCode, 1);
      expect(
        _annotations(result, 'error').single,
        allOf(contains('Poland%2C FA(3)'), contains('7 days'), contains('2025-12-01')),
      );
      expect(_days.readAsStringSync(), contains('Germany, XRechnung\t$_today\t'));
    });

    test('a validation starts the count again', () {
      polandValidated(30);
      expect(_validate(days: true).exitCode, 0);
      expect(_days.readAsStringSync(), contains('$_poland\t$_today\t$_todayText'));
    });

    test('a run that is not the daily one is never red for it', () {
      polandValidated(30);
      expect(_validate(silent: _polishServer).exitCode, 0);
    });
  });

  test('a server that refuses the connection is given up after two attempts', () {
    // the real curl, against a port of this machine nobody listens on
    final result = Process.runSync('bash', [
      '-c',
      'set -euo pipefail; '
          '''eval "\$(sed -n '/^download() {/,/^}/p' $_script)"; '''
          'EINVOICE_RETRY_PAUSE_SECONDS=0; '
          'download http://127.0.0.1:1/a.xsd "\$0/a.xsd" || cat "\$0/a.xsd.missing"',
      _tmp.path,
    ]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect('${result.stdout}', contains('127.0.0.1:1 did not answer in two attempts'));
    expect('curl:'.allMatches('${result.stderr}'), hasLength(2));
  });

  test('both attempts and the pause between them stay within two minutes', () {
    final script = File(_script).readAsStringSync();
    final attempt = RegExp(r'--max-time (\d+)').allMatches(script).single.group(1)!;
    final pause = RegExp(r'RETRY_PAUSE_SECONDS:-(\d+)').allMatches(script).single.group(1)!;
    expect(2 * int.parse(attempt) + int.parse(pause), lessThanOrEqualTo(120));
  });

  group('the workflow', () {
    final workflow = File('.github/workflows/einvoice-validate.yml').readAsStringSync();

    test('runs every day and takes the verdict of the script as it is', () {
      expect(workflow, contains(RegExp(r"schedule:\n(\s+#.*\n)*\s+- cron: '")));
      expect(workflow, isNot(contains('exit 0')));
      expect(workflow, isNot(contains('install_or_skip')),
          reason: 'a run that skips every step is green and validated nothing');
    });

    test('counts the days in the daily run only', () {
      expect(
        workflow,
        contains(r'if [ "$GITHUB_EVENT_NAME" = schedule ]; then export EINVOICE_DAYS='),
      );
    });

    test('saves under a key of the run, also after a red one', () {
      final saves = workflow.split('\n      - ').where((s) => s.contains('actions/cache/save@'));
      expect(saves, hasLength(2));
      for (final step in saves) {
        expect(step, contains('!cancelled()'));
        expect(step, contains(r'${{ github.run_id }}-${{ github.run_attempt }}'));
      }
      expect(workflow, isNot(contains('hashFiles')));
      expect('restore-keys:'.allMatches(workflow), hasLength(2));
    });
  });
}
