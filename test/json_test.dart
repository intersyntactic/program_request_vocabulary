import 'dart:convert';

import 'package:is_program_request_vocabulary/is_program_request_vocabulary.dart';
import 'package:is_relative_path_vocabulary/is_relative_path_vocabulary.dart';
import 'package:test/test.dart';

/// A [FormatException] whose message holds [text].
Matcher _refusedNaming(String text) => throwsA(
  isA<FormatException>().having((e) => e.message, 'message', contains(text)),
);

/// [value] through JSON text and back, as it would cross a wire.
Object? _overTheWire(Object? value) => jsonDecode(jsonEncode(value));

void main() {
  group('ProgramName', () {
    test('is a JSON string and round-trips', () {
      final name = ProgramName.parse('git')!;
      expect(jsonEncode(name.toJson()), '"git"');
      expect(ProgramName.fromJson(_overTheWire(name.toJson())), name);
    });

    test('refuses a name that breaks the rule, or a non-string', () {
      expect(() => ProgramName.fromJson('git status'), _refusedNaming('git'));
      expect(() => ProgramName.fromJson('/bin/sh'), throwsFormatException);
      expect(() => ProgramName.fromJson(3), throwsFormatException);
      expect(() => ProgramName.fromJson(null), throwsFormatException);
    });

    test('refuses a path, a dot name or a NUL: a program is named', () {
      for (final raw in [
        '/bin/sh',
        '../../x',
        './gradlew',
        'bin/git',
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
      final decoded = Args.fromJson({'args': <Object?>[]});
      expect(decoded.stdin, isNull);
      expect(decoded.inFolder, RelativePath.root);
    });

    test('refuses an unknown key, naming it', () {
      expect(
        () => Args.fromJson({'args': <Object?>[], 'stdn': 'x'}),
        _refusedNaming('stdn'),
      );
    });

    test('refuses an inFolder not in normal form, naming it', () {
      for (final raw in ['/a', 'a/./b', 'a/']) {
        expect(
          () => Args.fromJson({'args': <Object?>[], 'inFolder': raw}),
          _refusedNaming('inFolder'),
          reason: raw,
        );
      }
    });

    test('refuses a non-string argument or a non-object', () {
      expect(
        () => Args.fromJson({
          'args': ['a', 3],
        }),
        _refusedNaming('args'),
      );
      expect(() => Args.fromJson(['status']), throwsFormatException);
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

    test('refuses an unknown kind, naming the field', () {
      expect(
        () => ExecResult.fromJson({
          'kind': 'crashed',
          'stdout': '',
          'stderr': '',
        }),
        _refusedNaming('kind'),
      );
    });

    test("refuses a key its case doesn't read, naming it", () {
      expect(
        () => ExecResult.fromJson({
          'kind': 'exited',
          'exitCode': 0,
          'why': 'x',
          'stdout': '',
          'stderr': '',
        }),
        _refusedNaming('why'),
      );
      expect(
        () => ExecResult.fromJson({
          'kind': 'killed',
          'why': 'x',
          'exitCode': 0,
          'stdout': '',
          'stderr': '',
        }),
        _refusedNaming('exitCode'),
      );
    });

    test('refuses a missing field or a non-integer exit code', () {
      expect(
        () => ExecResult.fromJson({
          'kind': 'exited',
          'exitCode': 0,
          'stdout': '',
        }),
        _refusedNaming('stderr'),
      );
      expect(
        () => ExecResult.fromJson({
          'kind': 'exited',
          'exitCode': 1.5,
          'stdout': '',
          'stderr': '',
        }),
        _refusedNaming('exitCode'),
      );
    });
  });
}
