import 'dart:convert';

import 'package:checked_json/checked_json.dart';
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
        '{"args":["status"],"inFolder":"","stdin":null}',
      );
      expect(
        jsonEncode(
          Args.parse(
            ['a'],
            stdin: 'x',
            inFolder: RelativePath('sub'),
          )!.toJson(),
        ),
        '{"args":["a"],"inFolder":"sub","stdin":"x"}',
      );
    });

    test('refuses a lone surrogate or noncharacter in an argument, stdin or '
        'the folder', () {
      for (final refused in _notInterchange) {
        final text = 'a${refused}b';
        final why = refused.codeUnits.toString();
        expect(Args.parse(['x', text]), isNull, reason: why);
        expect(Args.parse([], stdin: text), isNull, reason: why);
        expect(RelativePath.parse(text), isNull, reason: why);
      }
    });

    test('accepts a surrogate pair and a replacement character', () {
      final args = Args.parse(['\u{1F600}'], stdin: '\uFFFD')!;
      final decoded = Args.fromJson(_overTheWire(args.toJson()));
      expect(decoded.args, ['\u{1F600}']);
      expect(decoded.stdin, '\uFFFD');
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
      expect(decoded.stdin, isNull);
      expect(decoded.inFolder, RelativePath.root);
    });

    test('round-trips with stdin and inFolder set', () {
      final args = Args.parse(
        ['a', 'b'],
        stdin: 'input',
        inFolder: RelativePath('sub'),
      )!;
      final decoded = Args.fromJson(_overTheWire(args.toJson()));
      expect(decoded.args, args.args);
      expect(decoded.stdin, args.stdin);
      expect(decoded.inFolder, args.inFolder);
    });

    test('reads a missing stdin and inFolder as none and the root', () {
      final decoded = Args.fromJson(_wire('{"args":[]}'));
      expect(decoded.stdin, isNull);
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

  group('RunResult', () {
    test('writes its keys in sorted order', () {
      expect(
        jsonEncode(const Exited(0, stdout: 'out\n', stderr: 'err\n').toJson()),
        '{"exitCode":0,"kind":"exited","stderr":"err\\n","stdout":"out\\n"}',
      );
      expect(
        jsonEncode(
          const Killed('timed out after 5s', stdout: '', stderr: '').toJson(),
        ),
        '{"kind":"killed","stderr":"","stdout":"","why":"timed out after 5s"}',
      );
    });

    test('refuses to write text JSON may not carry, at its field', () {
      for (final (field, text, result) in [
        ('stdout', 'a﷐b', const Exited(0, stdout: 'a﷐b', stderr: '')),
        ('stderr', 'a￾b', const Exited(1, stdout: '', stderr: 'a￾b')),
        ('stdout', 'a\uD800b', const Exited(0, stdout: 'a\uD800b', stderr: '')),
        ('why', 'a﷯b', const Killed('a﷯b', stdout: '', stderr: '')),
      ]) {
        expect(result.toJson, _refusedAt(field, sent: text), reason: field);
      }
    });

    test('round-trips Exited', () {
      final decoded = RunResult.fromJson(
        _overTheWire(const Exited(1, stdout: 'out', stderr: 'no').toJson()),
      );
      expect(
        decoded,
        isA<Exited>()
            .having((e) => e.exitCode, 'exitCode', 1)
            .having((e) => e.stdout, 'stdout', 'out')
            .having((e) => e.stderr, 'stderr', 'no'),
      );
    });

    test('round-trips Killed', () {
      final decoded = RunResult.fromJson(
        _overTheWire(
          const Killed('timed out', stdout: '', stderr: 'err').toJson(),
        ),
      );
      expect(
        decoded,
        isA<Killed>()
            .having((k) => k.why, 'why', 'timed out')
            .having((k) => k.stderr, 'stderr', 'err'),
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

  group('RunResult as an Outcome output', () {
    Outcome<RunResult> read(String text) =>
        Outcome.fromJson(_wire(text), RunResult.fromJson);

    test('round-trips a Ran', () {
      const ran = Ran<RunResult>(Exited(0, stdout: 'ok', stderr: ''));
      final back = Outcome.fromJson(
        _overTheWire(ran.toJson((r) => r.toJson())),
        RunResult.fromJson,
      );
      expect(
        back,
        isA<Ran<RunResult>>().having(
          (r) => r.output,
          'output',
          isA<Exited>().having((e) => e.stdout, 'stdout', 'ok'),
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
