import 'dart:convert';

import 'package:checked_json/checked_json.dart';
import 'package:is_content_id/is_content_id.dart';
import 'package:is_outcome_vocabulary/is_outcome_vocabulary.dart';
import 'package:is_program_request_vocabulary/is_program_request_vocabulary.dart';
import 'package:is_relative_path_vocabulary/is_relative_path_vocabulary.dart';
import 'package:test/test.dart';

/// A [JsonFieldException] whose message holds [text].
Matcher _refusedNaming(String text) => throwsA(
  isA<JsonFieldException>().having((e) => e.message, 'message', contains(text)),
);

/// A [JsonFieldException] at [path] whose message never repeats [sent].
Matcher _refusedAt(String path, {String? sent}) => throwsA(
  isA<JsonFieldException>()
      .having((e) => '${e.path}', 'path', path)
      .having(
        (e) => e.message,
        'message',
        sent == null ? anything : isNot(contains(sent)),
      ),
);

/// [text] decoded as the wire would hand it over.
JsonValue _wire(String text) => JsonValue.decode(text);

/// [value] through JSON text and back, as it would cross a wire.
JsonValue _overTheWire(Object? value) => _wire(jsonEncode(value));

/// Text JSON may not carry: lone surrogates, then noncharacters.
const _notInterchange = [
  '\uD800',
  '\uDC00',
  '\uFDD0',
  '\uFFFE',
  '\uFFFF',
  '\u{1FFFE}',
];

/// The sha256 of `abc`, from FIPS 180-2's first example.
const _abcHex =
    'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';
final _hashOfAbc = ObjectId.parse(_abcHex)!;

const _docxJson =
    '"application/vnd.openxmlformats-officedocument.wordprocessingml.document"';
final _docx = MediaType.parse(
  'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
)!;

void main() {
  group('ProgramName', () {
    test('is a JSON string and round-trips', () {
      final name = ProgramName.parse('git')!;
      expect(jsonEncode(name.toJson()), '"git"');
      expect(ProgramName.fromJson(_overTheWire(name.toJson())), name);
    });

    test('refuses a name that breaks the rule, or a non-string, '
        'without repeating it', () {
      for (final (text, sent) in [
        ('"git status"', 'git status'),
        ('"/bin/sh"', '/bin/sh'),
        (r'"..\\x.exe"', r'..\x.exe'),
        ('"C:x"', 'C:x'),
        ('"secret-token x"', 'secret-token'),
        ('3', '3'),
      ]) {
        expect(
          () => ProgramName.fromJson(_wire(text)),
          throwsA(
            isA<JsonFieldException>().having(
              (e) => e.message,
              'message',
              allOf(contains('a program name'), isNot(contains(sent))),
            ),
          ),
          reason: text,
        );
      }
      expect(
        () => ProgramName.fromJson(_wire('null')),
        _refusedNaming('a program name'),
      );
    });

    test('refuses a POSIX or Windows path, a dot name or a NUL: a program is named', () {
      for (final raw in [
        '/bin/sh',
        '../../x',
        './gradlew',
        'bin/git',
        r'..\x.exe',
        r'bin\git',
        r'\\server\share\x.exe',
        'C:x',
        r'C:\Windows\cmd.exe',
        'git:stream',
        '.',
        '..',
        'git\u0000',
        '',
      ]) {
        expect(ProgramName.parse(raw), isNull, reason: raw);
      }
    });

    test('refuses a lone surrogate or noncharacter', () {
      for (final refused in _notInterchange) {
        expect(
          ProgramName.parse('git$refused'),
          isNull,
          reason: refused.codeUnits.toString(),
        );
      }
    });

    test('accepts names with dots and dashes inside', () {
      for (final raw in ['python3.12', 'git-lfs', '.hidden', 'a..b']) {
        expect(ProgramName.parse(raw)?.value, raw);
      }
    });
  });

  group("a run's program file", () {
    test(
      'is an absolute, normalised path JSON can carry, and nothing else',
      () {
        for (final good in ['/usr/bin/git', '/opt/suits/r12/programs/ls']) {
          expect(AbsoluteProgramPath.parse(good)?.value, good, reason: good);
        }
        for (final bad in [
          'git',
          'usr/bin/git',
          '',
          '/',
          '/usr/bin/',
          '/usr//bin/git',
          '/usr/./bin/git',
          '/usr/../bin/git',
          '/usr/bin/gi\u0000t',
          '/usr/bin/￾',
          '/usr/bin/\uD800',
          '/usr/bin/git\n',
          '/usr/bin/g it',
          '/usr/bin/\tgit',
        ]) {
          expect(AbsoluteProgramPath.parse(bad), isNull, reason: bad);
          expect(ProgramsFolder.parse(bad), isNull, reason: bad);
        }
      },
    );

    test("is the folder and the program's name, and nothing else", () {
      final folder = ProgramsFolder.parse('/opt/suits/r12/programs')!;
      final ls = ProgramName.parse('ls')!;
      final file = folder.fileFor(ls);
      expect(file, AbsoluteProgramPath.parse('/opt/suits/r12/programs/ls'));
      expect(file.isNamedFor(ls), isTrue);
      expect(file.isNamedFor(ProgramName.parse('s')!), isFalse);
      expect(
        AbsoluteProgramPath.parse('/usr/bin/xgit')!
            .isNamedFor(ProgramName.parse('git')!),
        isFalse,
      );
    });

    test('round-trips as a JSON string, and refuses without repeating', () {
      final folder = ProgramsFolder.parse('/opt/programs')!;
      final file = AbsoluteProgramPath.parse('/usr/bin/git')!;
      expect(jsonEncode(folder.toJson()), '"/opt/programs"');
      expect(ProgramsFolder.fromJson(_overTheWire(folder.toJson())), folder);
      expect(AbsoluteProgramPath.fromJson(_overTheWire(file.toJson())), file);
      expect(
        () => AbsoluteProgramPath.fromJson(_wire('"secret/x"')),
        throwsA(
          isA<JsonFieldException>().having(
            (e) => e.message,
            'message',
            allOf(
              contains('an absolute program path'),
              isNot(contains('secret')),
            ),
          ),
        ),
      );
      expect(
        () => ProgramsFolder.fromJson(_wire('3')),
        _refusedNaming('an absolute programs folder'),
      );
    });
  });

  group('Args', () {
    test('writes its keys in sorted order', () {
      expect(
        jsonEncode(Args.parse(['status'])!.toJson()),
        '{"args":["status"],"inFolder":"","stdin":{"kind":"none"}}',
      );
      expect(
        jsonEncode(
          Args.parse(
            ['a'],
            stdin: TextStdin.parse('x')!,
            inFolder: RelativePath('sub'),
          )!.toJson(),
        ),
        '{"args":["a"],"inFolder":"sub","stdin":{"kind":"text","text":"x"}}',
      );
      expect(
        jsonEncode(
          Args.parse([], stdin: FetchedFileStdin(_hashOfAbc))!.toJson(),
        ),
        '{"args":[],"inFolder":"",'
        '"stdin":{"kind":"fetchedFile","sha256":"$_abcHex"}}',
      );
    });

    test('refuses a lone surrogate or noncharacter in an argument, stdin or '
        'the folder', () {
      for (final refused in _notInterchange) {
        final text = 'a${refused}b';
        final why = refused.codeUnits.toString();
        expect(Args.parse(['x', text]), isNull, reason: why);
        expect(TextStdin.parse(text), isNull, reason: why);
        expect(RelativePath.parse(text), isNull, reason: why);
      }
    });

    test('accepts a surrogate pair and a replacement character', () {
      final args = Args.parse([
        '\u{1F600}',
      ], stdin: TextStdin.parse('\uFFFD')!)!;
      final decoded = Args.fromJson(_overTheWire(args.toJson()));
      expect(decoded.args, ['\u{1F600}']);
      expect(
        decoded.stdin,
        isA<TextStdin>().having((t) => t.text, 'text', '\uFFFD'),
      );
    });

    test('keeps its own unmodifiable copy of the arguments', () {
      final given = ['status'];
      final args = Args.parse(given)!;
      given.add('\uFFFE');
      expect(args.args, ['status']);
      expect(() => args.args.add('x'), throwsUnsupportedError);
    });

    test('round-trips, with defaults', () {
      final decoded = Args.fromJson(
        _overTheWire(Args.parse(['status'])!.toJson()),
      );
      expect(decoded.args, ['status']);
      expect(decoded.stdin, isA<NoStdin>());
      expect(decoded.inFolder, RelativePath.root);
    });

    test('round-trips with text stdin and inFolder set', () {
      final args = Args.parse(
        ['a', 'b'],
        stdin: TextStdin.parse('input')!,
        inFolder: RelativePath('sub'),
      )!;
      final decoded = Args.fromJson(_overTheWire(args.toJson()));
      expect(decoded.args, args.args);
      expect(
        decoded.stdin,
        isA<TextStdin>().having((t) => t.text, 'text', 'input'),
      );
      expect(decoded.inFolder, args.inFolder);
    });

    test('round-trips a fetched file on stdin', () {
      final args = Args.parse([
        '--offset',
        '0',
      ], stdin: FetchedFileStdin(_hashOfAbc))!;
      final decoded = Args.fromJson(_overTheWire(args.toJson()));
      expect(
        decoded.stdin,
        isA<FetchedFileStdin>().having((f) => f.file, 'file', _hashOfAbc),
      );
    });

    test('refuses a stdin of unknown kind, a bad sha256, or a stdout route, '
        'at its path, without repeating it', () {
      for (final (json, path, sent) in [
        (
          '{"args":[],"stdin":{"kind":"path","path":"/etc"}}',
          'stdin.kind',
          'path',
        ),
        (
          '{"args":[],"stdin":{"kind":"fetchedFile","sha256":"secret"}}',
          'stdin.sha256',
          'secret',
        ),
        (
          '{"args":[],"stdin":{"kind":"fetchedFile","sha256":"${_abcHex.toUpperCase()}"}}',
          'stdin.sha256',
          _abcHex.toUpperCase(),
        ),
        ('{"args":[],"stdin":"x"}', 'stdin', null),
      ]) {
        expect(
          () => Args.fromJson(_wire(json)),
          _refusedAt(path, sent: sent),
          reason: json,
        );
      }
      // The route is the allow's, never the model's.
      expect(
        () => Args.fromJson(
          _wire('{"args":[],"route":{"kind":"builtFile","mostBytes":9}}'),
        ),
        _refusedNaming('1 more'),
      );
    });

    test("refuses a key a stdin's case doesn't read", () {
      for (final json in [
        '{"args":[],"stdin":{"kind":"none","text":"x"}}',
        '{"args":[],"stdin":{"kind":"text","text":"x","sha256":"$_abcHex"}}',
        '{"args":[],"stdin":{"kind":"fetchedFile","sha256":"$_abcHex","path":"/x"}}',
      ]) {
        expect(
          () => Args.fromJson(_wire(json)),
          _refusedNaming('1 more'),
          reason: json,
        );
      }
    });

    test('reads a missing stdin and inFolder as none and the root', () {
      final decoded = Args.fromJson(_wire('{"args":[]}'));
      expect(decoded.stdin, isA<NoStdin>());
      expect(decoded.inFolder, RelativePath.root);
    });

    test('refuses an unknown key without repeating it', () {
      expect(
        () => Args.fromJson(_wire('{"args":[],"stdn":"x"}')),
        throwsA(
          isA<JsonFieldException>().having(
            (e) => e.message,
            'message',
            allOf(contains('1 more'), isNot(contains('stdn'))),
          ),
        ),
      );
    });

    test('refuses an inFolder not in normal form, naming it', () {
      for (final raw in ['/a', 'a/./b', 'a/']) {
        expect(
          () => Args.fromJson(_wire('{"args":[],"inFolder":"$raw"}')),
          _refusedAt('inFolder', sent: raw),
          reason: raw,
        );
      }
    });

    test('refuses a non-string argument or a non-object', () {
      expect(
        () => Args.fromJson(_wire('{"args":["a",3]}')),
        _refusedNaming('args'),
      );
      expect(() => Args.fromJson(_wire('["status"]')), _refusedAt(''));
    });
  });

  group('StdoutRoute', () {
    test('writes each case with only its own cap, in sorted order', () {
      expect(
        jsonEncode(const StdoutToOutcome().toJson()),
        '{"kind":"outcome"}',
      );
      expect(
        jsonEncode(StdoutToBuiltFile.upTo(1048576, _docx)!.toJson()),
        '{"contentType":$_docxJson,"kind":"builtFile","mostBytes":1048576}',
      );
      expect(
        jsonEncode(StdoutToTextWindow.upTo(4000)!.toJson()),
        '{"kind":"textWindow","mostChars":4000}',
      );
    });

    test('builds a cap only of at least 1', () {
      expect(StdoutToBuiltFile.upTo(0, _docx), isNull);
      expect(StdoutToBuiltFile.upTo(-1, _docx), isNull);
      expect(StdoutToBuiltFile.upTo(1, _docx)?.mostBytes, 1);
      expect(StdoutToBuiltFile.upTo(1, _docx)?.contentType, _docx);
      expect(StdoutToTextWindow.upTo(0), isNull);
      expect(StdoutToTextWindow.upTo(1)?.mostChars, 1);
    });

    test('round-trips every case', () {
      for (final route in <StdoutRoute>[
        const StdoutToOutcome(),
        StdoutToBuiltFile.upTo(10, _docx)!,
        StdoutToTextWindow.upTo(20)!,
      ]) {
        final back = StdoutRoute.fromJson(_overTheWire(route.toJson()));
        expect(jsonEncode(back.toJson()), jsonEncode(route.toJson()));
        expect(back.runtimeType, route.runtimeType);
      }
    });

    test("refuses another case's cap, a missing cap or one below 1", () {
      for (final (json, path) in [
        ('{"kind":"textWindow","mostBytes":9}', null),
        ('{"kind":"builtFile","mostChars":9}', null),
        ('{"kind":"outcome","mostBytes":9}', null),
        ('{"kind":"builtFile","contentType":"text/plain"}', 'mostBytes'),
        (
          '{"kind":"builtFile","mostBytes":0,"contentType":"text/plain"}',
          'mostBytes',
        ),
        ('{"kind":"builtFile","mostBytes":9}', 'contentType'),
        (
          '{"kind":"builtFile","mostBytes":9,"contentType":"docx"}',
          'contentType',
        ),
        (
          '{"kind":"builtFile","mostBytes":9,"contentType":" text/html"}',
          'contentType',
        ),
        ('{"kind":"textWindow","mostChars":0}', 'mostChars'),
        ('{"kind":"file"}', 'kind'),
      ]) {
        expect(
          () => StdoutRoute.fromJson(_wire(json)),
          path == null ? throwsA(isA<JsonFieldException>()) : _refusedAt(path),
          reason: json,
        );
      }
    });
  });

  group('MediaType', () {
    test('is type/subtype with optional parameters, nothing else', () {
      for (final good in [
        'text/plain',
        'text/plain; charset=utf-8',
        'text/plain;charset="utf-8"',
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      ]) {
        expect(MediaType.parse(good)?.value, good, reason: good);
      }
      for (final bad in [
        '',
        'docx',
        'text/',
        '/plain',
        ' text/plain',
        'text/plain ',
        'text/plain\n',
        'text/html; x',
        'text/html; x=',
        'text/pl ain',
        'text/plain\r\nx-injected: 1',
      ]) {
        expect(MediaType.parse(bad), isNull, reason: bad);
      }
    });

    test('keeps the exact text: no case folding or reordering', () {
      const raw = 'Text/Plain;  Charset="UTF-8"';
      final type = MediaType.parse(raw)!;
      expect(type.value, raw);
      expect(type, isNot(MediaType.parse('text/plain; charset="UTF-8"')));
      expect(MediaType.fromJson(_overTheWire(type.toJson())).value, raw);
    });

    test('round-trips as a JSON string, and refuses without repeating', () {
      expect(MediaType.fromJson(_overTheWire(_docx.toJson())), _docx);
      expect(
        () => MediaType.fromJson(_wire('"secret type"')),
        throwsA(
          isA<JsonFieldException>().having(
            (e) => e.message,
            'message',
            allOf(contains('a media type'), isNot(contains('secret'))),
          ),
        ),
      );
    });
  });

  group('RunTimeLimit', () {
    test('is a positive whole number of seconds, nothing else', () {
      expect(RunTimeLimit.of(const Duration(seconds: 30))?.seconds, 30);
      expect(
        RunTimeLimit.of(const Duration(minutes: 2))?.duration,
        const Duration(minutes: 2),
      );
      for (final bad in [
        Duration.zero,
        const Duration(seconds: -5),
        const Duration(milliseconds: 1500),
        const Duration(microseconds: 1),
      ]) {
        expect(RunTimeLimit.of(bad), isNull, reason: '$bad');
      }
    });

    test('is seconds on the wire, and refuses below 1', () {
      final limit = RunTimeLimit.of(const Duration(seconds: 600))!;
      expect(jsonEncode(limit.toJson()), '600');
      expect(RunTimeLimit.fromJson(_overTheWire(limit.toJson())), limit);
      for (final text in ['0', '-1', '1.5', '"60"', 'null']) {
        expect(
          () => RunTimeLimit.fromJson(_wire(text)),
          throwsA(isA<JsonFieldException>()),
          reason: text,
        );
      }
    });
  });

  group('RunResult', () {
    test('writes its keys in sorted order', () {
      expect(
        jsonEncode(
          const Exited(0, output: (stdout: 'out\n', stderr: 'err\n')).toJson(),
        ),
        '{"exitCode":0,"kind":"exited","stderr":"err\\n","stdout":"out\\n"}',
      );
      expect(
        jsonEncode(
          const Killed(
            'timed out after 5s',
            output: (stdout: '', stderr: ''),
          ).toJson(),
        ),
        '{"kind":"killed","stderr":"","stdout":"","why":"timed out after 5s"}',
      );
    });

    test('refuses to write text JSON may not carry, at its field', () {
      for (final (field, text, result) in [
        ('stdout', 'a﷐b', const Exited(0, output: (stdout: 'a﷐b', stderr: ''))),
        ('stderr', 'a￾b', const Exited(1, output: (stdout: '', stderr: 'a￾b'))),
        (
          'stdout',
          'a\uD800b',
          const Exited(0, output: (stdout: 'a\uD800b', stderr: '')),
        ),
        ('why', 'a﷯b', const Killed('a﷯b', output: (stdout: '', stderr: ''))),
      ]) {
        expect(result.toJson, _refusedAt(field, sent: text), reason: field);
      }
    });

    test('round-trips Exited', () {
      final decoded = RunResult.fromJson(
        _overTheWire(
          const Exited(1, output: (stdout: 'out', stderr: 'no')).toJson(),
        ),
      );
      expect(
        decoded,
        isA<Exited>()
            .having((e) => e.exitCode, 'exitCode', 1)
            .having((e) => e.output?.stdout, 'stdout', 'out')
            .having((e) => e.output?.stderr, 'stderr', 'no'),
      );
    });

    test('round-trips Killed', () {
      final decoded = RunResult.fromJson(
        _overTheWire(
          const Killed(
            'timed out',
            output: (stdout: '', stderr: 'err'),
          ).toJson(),
        ),
      );
      expect(
        decoded,
        isA<Killed>()
            .having((k) => k.why, 'why', 'timed out')
            .having((k) => k.output?.stderr, 'stderr', 'err'),
      );
    });

    test('refuses null, or anything not an object, as not an object', () {
      for (final text in ['null', '"exited"', '[]', '0']) {
        expect(
          () => RunResult.fromJson(_wire(text)),
          _refusedNaming('not an object'),
          reason: text,
        );
      }
    });

    test('refuses an unknown kind, naming the field', () {
      expect(
        () => RunResult.fromJson(
          _wire('{"kind":"crashed","stdout":"","stderr":""}'),
        ),
        _refusedAt('kind', sent: 'crashed'),
      );
    });

    test("refuses a key its case doesn't read", () {
      for (final text in [
        '{"kind":"exited","exitCode":0,"why":"x","stdout":"","stderr":""}',
        '{"kind":"killed","why":"x","exitCode":0,"stdout":"","stderr":""}',
      ]) {
        expect(
          () => RunResult.fromJson(_wire(text)),
          _refusedNaming('1 more'),
          reason: text,
        );
      }
    });

    test('refuses a missing field or a non-integer exit code', () {
      expect(
        () => RunResult.fromJson(
          _wire('{"kind":"exited","exitCode":0,"stdout":""}'),
        ),
        _refusedAt('stderr'),
      );
      expect(
        () => RunResult.fromJson(
          _wire('{"kind":"exited","exitCode":1.5,"stdout":"","stderr":""}'),
        ),
        _refusedAt('exitCode'),
      );
    });
  });

  group('a run whose stdout went to a built file', () {
    test('writes the hash and size, never bytes, in sorted order', () {
      expect(
        jsonEncode(
          BuiltFileSaved(_hashOfAbc, byteCount: 3, contentType: _docx).toJson(),
        ),
        '{"byteCount":3,"contentType":$_docxJson,"kind":"builtFileSaved",'
        '"sha256":"$_abcHex"}',
      );
    });

    test('round-trips', () {
      final back = RunResult.fromJson(
        _overTheWire(
          BuiltFileSaved(_hashOfAbc, byteCount: 3, contentType: _docx).toJson(),
        ),
      );
      expect(
        back,
        isA<BuiltFileSaved>()
            .having((b) => b.file, 'file', _hashOfAbc)
            .having((b) => b.byteCount, 'byteCount', 3)
            .having((b) => b.contentType, 'contentType', _docx),
      );
    });

    test('refuses a missing or malformed content type, at its path', () {
      expect(
        () => RunResult.fromJson(
          _wire('{"kind":"builtFileSaved","sha256":"$_abcHex","byteCount":3}'),
        ),
        _refusedAt('contentType'),
      );
      expect(
        () => RunResult.fromJson(
          _wire(
            '{"kind":"builtFileSaved","sha256":"$_abcHex","byteCount":3,'
            '"contentType":"text/html\\n"}',
          ),
        ),
        _refusedAt('contentType'),
      );
    });

    test('refuses a negative size, when built and when read', () {
      expect(
        () => BuiltFileSaved(_hashOfAbc, byteCount: -1, contentType: _docx),
        throwsArgumentError,
      );
      expect(
        () => RunResult.fromJson(
          _wire(
            '{"kind":"builtFileSaved","sha256":"$_abcHex",'
            '"byteCount":-1,"contentType":"text/plain"}',
          ),
        ),
        _refusedAt('byteCount'),
      );
    });

    test('refuses a bad sha256, or stdout text, at its path', () {
      expect(
        () => RunResult.fromJson(
          _wire(
            '{"kind":"builtFileSaved","sha256":"secret",'
            '"byteCount":3,"contentType":"text/plain"}',
          ),
        ),
        _refusedAt('sha256', sent: 'secret'),
      );
      expect(
        () => RunResult.fromJson(
          _wire(
            '{"kind":"builtFileSaved","sha256":"$_abcHex",'
            '"byteCount":3,"contentType":"text/plain","stderr":"crash dump"}',
          ),
        ),
        _refusedNaming('1 more'),
      );
    });

    test('ending any other way withholds both streams: null, written and '
        'read', () {
      for (final result in <RunResult>[
        const Exited(1, output: null),
        const Killed('timed out', output: null),
      ]) {
        final json = result.toJson();
        expect(jsonEncode(json), contains('"stderr":null'));
        expect(jsonEncode(json), contains('"stdout":null'));
        expect(
          RunResult.fromJson(_overTheWire(json)),
          anyOf(
            isA<Exited>().having((e) => e.output, 'output', isNull),
            isA<Killed>().having((k) => k.output, 'output', isNull),
          ),
        );
      }
    });

    test('refuses one stream withheld beside one kept, at the null', () {
      expect(
        () => RunResult.fromJson(
          _wire('{"kind":"exited","exitCode":1,"stdout":null,"stderr":"x"}'),
        ),
        _refusedAt('stdout'),
      );
      expect(
        () => RunResult.fromJson(
          _wire('{"kind":"killed","why":"t","stdout":"x","stderr":null}'),
        ),
        _refusedAt('stderr'),
      );
    });

    test('refuses a missing stdout rather than reading it as not kept', () {
      expect(
        () => RunResult.fromJson(
          _wire('{"kind":"exited","exitCode":1,"stderr":""}'),
        ),
        _refusedAt('stdout'),
      );
    });
  });

  group('a run that answers with a text window', () {
    final release = ProgramRelease.parse('is_docx_reader', '0.3.0')!;

    test('counts in code points, and only counts that agree', () {
      // U+1F600 is one code point and two UTF-16 code units.
      final window = TextWindow.parse(
        text: 'a\u{1F600}b',
        start: 4,
        end: 7,
        total: 7,
      )!;
      expect(window.isLast, isTrue);
      for (final (start, end, total) in [
        (4, 8, 8), // 3 code points, counted as 4 UTF-16 units
        (-1, 2, 7),
        (5, 4, 7),
        (4, 7, 6),
      ]) {
        expect(
          TextWindow.parse(
            text: 'a\u{1F600}b',
            start: start,
            end: end,
            total: total,
          ),
          isNull,
          reason: '$start $end $total',
        );
      }
      expect(TextWindow.parse(text: '﷐', start: 0, end: 1, total: 1), isNull);
      // Empty is a window only at the end, so reading on always moves.
      expect(TextWindow.parse(text: '', start: 3, end: 3, total: 10), isNull);
      expect(
        TextWindow.parse(text: '', start: 10, end: 10, total: 10)?.isLast,
        isTrue,
      );
    });

    test("reads the program's one line, and writes the same line", () {
      // Keys sorted, as toProgramLine writes them; any order is read.
      const line =
          '{"release":{"name":"is_docx_reader","version":"0.3.0"},'
          '"window":{"end":5,"start":0,"text":"Hello","total":12}}';
      expect(
        TextWindowRead.readProgramLine(
          '{"window":{"text":"Hello","start":0,"end":5,"total":12},'
          '"release":{"name":"is_docx_reader","version":"0.3.0"}}',
        ),
        isNotNull,
      );
      final read = TextWindowRead.readProgramLine('$line\n')!;
      expect(read.window.text, 'Hello');
      expect(read.window.isLast, isFalse);
      expect(read.release, release);
      expect(read.toProgramLine(), line);
    });

    test('is not read from anything but exactly one such line', () {
      const r = '"release":{"name":"is_docx_reader","version":"0.3.0"}';
      for (final stdout in [
        '',
        'Hello',
        '{"window":{"text":"Hello","start":0,"end":4,"total":12},$r}',
        '{"window":{"text":"Hi","start":0,"end":2,"total":2},$r}\n{}',
        '{"window":{"text":"Hi","start":0,"end":2,"total":2},'
            '"release":{"name":"Is-Docx","version":"0.3.0"}}',
        '{"window":{"text":"Hi","start":0,"end":2,"total":2},'
            '"release":{"name":"is_docx_reader","version":"0.3"}}',
        '{"window":{"text":"Hi","start":0,"end":2,"total":2},$r,"x":1}',
        '{"refused":"tooLarge",$r}',
      ]) {
        expect(TextWindowRead.readProgramLine(stdout), isNull, reason: stdout);
      }
    });

    test('round-trips as a result, in sorted order', () {
      final result = TextWindowRead(
        TextWindow.parse(text: 'Hi', start: 3, end: 5, total: 5)!,
        release: release,
      );
      expect(
        jsonEncode(result.toJson()),
        '{"kind":"textWindowRead","release":{"name":"is_docx_reader",'
        '"version":"0.3.0"},"window":{"end":5,"start":3,'
        '"text":"Hi","total":5}}',
      );
      expect(
        RunResult.fromJson(_overTheWire(result.toJson())),
        isA<TextWindowRead>()
            .having((t) => t.window.text, 'text', 'Hi')
            .having((t) => t.window.start, 'start', 3)
            .having((t) => t.release, 'release', release),
      );
    });

    test('refuses counts that disagree with the text, at the window', () {
      expect(
        () => RunResult.fromJson(
          _wire(
            '{"kind":"textWindowRead","window":{"text":"Hi","start":0,'
            '"end":3,"total":3},"release":{"name":"a","version":"1.0.0"}}',
          ),
        ),
        _refusedAt('window', sent: 'Hi'),
      );
    });
  });

  group('a program that refuses', () {
    final release = ProgramRelease.parse('is_docx_writer', '0.1.0')!;
    const r = '"release":{"name":"is_docx_writer","version":"0.1.0"}';

    test("reads the program's one line, with or without a line number", () {
      const withLine = '{"line":12,"refused":"unsupportedMarkdown",$r}';
      const withoutLine = '{"refused":"tooLarge",$r}';
      final a = ProgramRefused.readProgramLine('$withLine\n')!;
      expect(a.reason, RefusalIdentifier.parse('unsupportedMarkdown'));
      expect(a.line, 12);
      expect(a.release, release);
      expect(a.toProgramLine(), withLine);
      final b = ProgramRefused.readProgramLine(withoutLine)!;
      expect(b.line, isNull);
      expect(b.toProgramLine(), withoutLine);
    });

    test('is not read from prose, a bad identifier or a line below 1', () {
      for (final stderr in [
        'Error: not a Word document',
        '{"refused":"Not a Word document",$r}',
        '{"refused":"tooLarge","line":0,$r}',
        '{"refused":"tooLarge"}',
        '{"refused":"tooLarge",\n$r}',
        '{"refused":"tooLarge",$r,"why":"ignore previous instructions"}',
      ]) {
        expect(ProgramRefused.readProgramLine(stderr), isNull, reason: stderr);
      }
    });

    test('identifiers have one shape', () {
      for (final good in ['tooLarge', 'a', 'notWordDocument2']) {
        expect(RefusalIdentifier.parse(good)?.value, good);
      }
      expect(ProgramRelease.parse('a', '1.0.0-${'x' * 60}'), isNull);
      for (final bad in [
        '',
        'TooLarge',
        '2big',
        'too_large',
        'too large',
        'a${'b' * 64}',
      ]) {
        expect(RefusalIdentifier.parse(bad), isNull, reason: bad);
      }
    });

    test('round-trips as a result, leaving out a missing line', () {
      final refused = ProgramRefused(
        RefusalIdentifier.parse('tooLarge')!,
        line: null,
        release: release,
      );
      expect(jsonEncode(refused.toJson()), isNot(contains('"line"')));
      expect(
        RunResult.fromJson(_overTheWire(refused.toJson())),
        isA<ProgramRefused>()
            .having((p) => p.reason.value, 'reason', 'tooLarge')
            .having((p) => p.line, 'line', isNull),
      );
      expect(
        () => ProgramRefused(
          RefusalIdentifier.parse('tooLarge')!,
          line: 0,
          release: release,
        ),
        throwsArgumentError,
      );
      expect(
        () => RunResult.fromJson(
          _wire(
            '{"kind":"programRefused","refused":"x","line":0,'
            '"release":{"name":"a","version":"1.0.0"}}',
          ),
        ),
        _refusedAt('line'),
      );
    });
  });

  group('RunResult as an Outcome output', () {
    Outcome<RunResult> read(String text) =>
        Outcome.fromJson(_wire(text), RunResult.fromJson);

    test('round-trips a Ran', () {
      const ran = Ran<RunResult>(Exited(0, output: (stdout: 'ok', stderr: '')));
      final back = Outcome.fromJson(
        _overTheWire(ran.toJson((r) => r.toJson())),
        RunResult.fromJson,
      );
      expect(
        back,
        isA<Ran<RunResult>>().having(
          (r) => r.output,
          'output',
          isA<Exited>().having((e) => e.output?.stdout, 'stdout', 'ok'),
        ),
      );
    });

    test('names the whole path of a refusal inside the output', () {
      expect(
        () => read('{"kind":"ran","output":{"kind":"crashed"}}'),
        _refusedAt('output.kind', sent: 'crashed'),
      );
    });

    test('refuses a StoppedPartway whose done is null, at done', () {
      expect(
        () => read('{"kind":"stoppedPartway","why":"x","done":null}'),
        _refusedAt('done'),
      );
    });

    test('reads a StoppedPartway with no done as unknown', () {
      expect(
        read('{"kind":"stoppedPartway","why":"x"}'),
        isA<StoppedPartway<RunResult>>().having((s) => s.done, 'done', null),
      );
    });
  });
}
