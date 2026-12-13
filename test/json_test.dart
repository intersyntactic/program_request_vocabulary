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

    test('accepts names with dots and dashes inside', () {
      for (final raw in ['python3.12', 'git-lfs', '.hidden', 'a..b']) {
        expect(ProgramName.parse(raw)?.value, raw);
      }
    });
  });

  group('Args', () {
    test('writes the same bytes as 0.1.0', () {
      expect(
        jsonEncode(const Args(['status']).toJson()),
        '{"args":["status"],"stdin":null,"inFolder":""}',
      );
      expect(
        jsonEncode(
          Args(['a'], stdin: 'x', inFolder: RelativePath('sub')).toJson(),
        ),
        '{"args":["a"],"stdin":"x","inFolder":"sub"}',
      );
    });

    test('round-trips, with defaults', () {
      final decoded = Args.fromJson(
        _overTheWire(const Args(['status']).toJson()),
      );
      expect(decoded.args, ['status']);
      expect(decoded.stdin, isNull);
      expect(decoded.inFolder, RelativePath.root);
    });

    test('round-trips with stdin and inFolder set', () {
      final args = Args(
        ['a', 'b'],
        stdin: 'input',
        inFolder: RelativePath('sub'),
      );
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

  group('ExecResult', () {
    test('writes the same bytes as 0.1.0', () {
      expect(
        jsonEncode(const Exited(0, stdout: 'out\n', stderr: 'err\n').toJson()),
        '{"kind":"exited","exitCode":0,"stdout":"out\\n","stderr":"err\\n"}',
      );
      expect(
        jsonEncode(
          const Killed('timed out after 5s', stdout: '', stderr: '').toJson(),
        ),
        '{"kind":"killed","why":"timed out after 5s","stdout":"","stderr":""}',
      );
    });

    test('round-trips Exited', () {
      final decoded = ExecResult.fromJson(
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
      final decoded = ExecResult.fromJson(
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
          () => ExecResult.fromJson(_wire(text)),
          _refusedNaming('not an object'),
          reason: text,
        );
      }
    });

    test('refuses an unknown kind, naming the field', () {
      expect(
        () => ExecResult.fromJson(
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
          () => ExecResult.fromJson(_wire(text)),
          _refusedNaming('1 more'),
          reason: text,
        );
      }
    });

    test('refuses a missing field or a non-integer exit code', () {
      expect(
        () => ExecResult.fromJson(
          _wire('{"kind":"exited","exitCode":0,"stdout":""}'),
        ),
        _refusedAt('stderr'),
      );
      expect(
        () => ExecResult.fromJson(
          _wire('{"kind":"exited","exitCode":1.5,"stdout":"","stderr":""}'),
        ),
        _refusedAt('exitCode'),
      );
    });
  });

  group('ExecResult as an Outcome output', () {
    Outcome<ExecResult> read(String text) =>
        Outcome.fromJson(_wire(text), ExecResult.fromJson);

    test('round-trips a Ran', () {
      const ran = Ran<ExecResult>(Exited(0, stdout: 'ok', stderr: ''));
      final back = Outcome.fromJson(
        _overTheWire(ran.toJson((r) => r.toJson())),
        ExecResult.fromJson,
      );
      expect(
        back,
        isA<Ran<ExecResult>>().having(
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
        isA<StoppedPartway<ExecResult>>().having((s) => s.done, 'done', null),
      );
    });
  });
}
