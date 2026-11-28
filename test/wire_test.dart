import 'dart:convert';

import 'package:is_outcome_vocabulary/is_outcome_vocabulary.dart';
import 'package:is_program_request_vocabulary/is_program_request_vocabulary.dart';
import 'package:is_relative_path_vocabulary/is_relative_path_vocabulary.dart';
import 'package:test/test.dart';

void main() {
  group('ProgramName', () {
    test('round-trips', () {
      final name = ProgramName.parse('git')!;
      expect(decodeProgramName(encodeProgramName(name)), name);
    });

    test('refuses whitespace', () {
      expect(() => decodeProgramName('git status'), throwsFormatException);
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

    test('a set encodes sorted and round-trips', () {
      final names = {
        for (final raw in ['git', 'dart', 'python3.12'])
          ProgramName.parse(raw)!,
      };
      expect(encodeProgramNames(names), ['dart', 'git', 'python3.12']);
      expect(
        decodeProgramNames(jsonDecode(jsonEncode(encodeProgramNames(names)))),
        names,
      );
      expect(encodeProgramNames({}), isEmpty);
      expect(decodeProgramNames(<Object?>[]), isEmpty);
    });

    test('a set refuses a non-list, a bad name or a duplicate, naming it', () {
      Matcher naming(String text) => throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains(text),
        ),
      );
      expect(() => decodeProgramNames('git'), naming('programs: not a list'));
      expect(() => decodeProgramNames(['git', 3]), naming('programs[1]'));
      expect(
        () => decodeProgramNames(['git', '/bin/sh']),
        naming('programs[1]'),
      );
      expect(
        () => decodeProgramNames(['git', 'dart', 'git']),
        naming('programs[2]: git is listed twice'),
      );
    });

    test('accepts names with dots and dashes inside', () {
      for (final raw in ['python3.12', 'git-lfs', '.hidden', 'a..b']) {
        expect(ProgramName.parse(raw)?.value, raw);
      }
    });
  });

  group('Args', () {
    test('round-trips, with defaults', () {
      final args = Args(['status']);
      final decoded = decodeArgs(encodeArgs(args));
      expect(decoded.args, args.args);
      expect(decoded.stdin, isNull);
      expect(decoded.inFolder, RelativePath.root);
    });

    test('round-trips with stdin and inFolder set', () {
      final args = Args(
        ['a', 'b'],
        stdin: 'input',
        inFolder: RelativePath('sub'),
      );
      final decoded = decodeArgs(encodeArgs(args));
      expect(decoded.args, args.args);
      expect(decoded.stdin, args.stdin);
      expect(decoded.inFolder, args.inFolder);
    });
  });

  group('ExecResult', () {
    test('round-trips Exited', () {
      final result = const Exited(0, stdout: 'out', stderr: '');
      final decoded = decodeExecResult(encodeExecResult(result)) as Exited;
      expect(decoded.exitCode, 0);
      expect(decoded.stdout, 'out');
    });

    test('round-trips Killed', () {
      final result = const Killed('timed out', stdout: '', stderr: 'err');
      final decoded = decodeExecResult(encodeExecResult(result)) as Killed;
      expect(decoded.why, 'timed out');
      expect(decoded.stderr, 'err');
    });
  });

  group('ProgramToRun', () {
    test('round-trips', () {
      final (program, args) = decodeProgramToRun(
        encodeProgramToRun(ProgramName.parse('git')!, Args(['status'])),
      );
      expect(program, ProgramName.parse('git'));
      expect(args.args, ['status']);
    });

    test('refuses a bad program, naming it', () {
      expect(
        () => decodeProgramToRun({
          'program': 'git status',
          'args': {'args': <String>[]},
        }),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('programToRun.program'),
          ),
        ),
      );
    });
  });

  group('ProgramRequest', () {
    final run = RunProgramRequest(
      ProgramName.parse('git')!,
      const Args(['status'], stdin: 'x'),
    );

    test('each kind is the exact JSON program_driver 0.2.2 reads', () {
      // program_driver's RunProgram.toJson, byte for byte.
      expect(
        jsonEncode(encodeProgramRequest(run)),
        jsonEncode({
          'kind': 'run',
          'programToRun': encodeProgramToRun(run.program, run.args),
        }),
      );
      expect(
        jsonEncode(encodeProgramRequest(const ListInstalledProgramsRequest())),
        '{"kind":"list"}',
      );
    });

    test('round-trips each kind', () {
      final decoded =
          decodeProgramRequest(encodeProgramRequest(run)) as RunProgramRequest;
      expect(decoded.program, run.program);
      expect(decoded.args.args, ['status']);
      expect(decoded.args.stdin, 'x');

      expect(
        decodeProgramRequest({'kind': 'list'}),
        isA<ListInstalledProgramsRequest>(),
      );
    });

    test('refuses an unknown kind, naming it', () {
      expect(
        () => decodeProgramRequest({'kind': 'kill'}),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('kill'),
          ),
        ),
      );
    });
  });

  group('Printed', () {
    test('round-trips', () {
      final decoded = decodePrinted(
        encodePrinted(const Printed(Channel.stderr, 'oops')),
      );
      expect(decoded.channel, Channel.stderr);
      expect(decoded.text, 'oops');
    });

    test('refuses an unknown channel', () {
      expect(
        () =>
            decodePrinted({'kind': 'printed', 'channel': 'stdlog', 'text': ''}),
        throwsFormatException,
      );
    });

    test('refuses a model reply piece, naming the kind', () {
      expect(
        () => decodePrinted({'kind': 'replyArriving', 'text': 'hi'}),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('printed.kind'),
          ),
        ),
      );
    });
  });

  group('ProgramMessage<Printed, ExecResult>', () {
    test('round-trips Reported', () {
      final decoded = decodeProgramMessage(
        encodeProgramMessage<Printed, ExecResult>(
          const Reported(Printed(Channel.stdout, 'out\n')),
          encodePrinted,
          encodeExecResult,
        ),
        decodePrinted,
        decodeExecResult,
      ) as Reported<Printed, ExecResult>;
      expect(decoded.progress.text, 'out\n');
    });

    test('round-trips Finished', () {
      final decoded = decodeProgramMessage(
        encodeProgramMessage<Printed, ExecResult>(
          Finished(Ran(const Exited(1, stdout: '', stderr: 'no'))),
          encodePrinted,
          encodeExecResult,
        ),
        decodePrinted,
        decodeExecResult,
      ) as Finished<Printed, ExecResult>;
      final exited = (decoded.outcome as Ran<ExecResult>).output as Exited;
      expect(exited.exitCode, 1);
      expect(exited.stderr, 'no');
    });

    // Bytes captured from enspyr-syd's program-driver socket: moving these
    // types must not move a single byte on the wire a deployed
    // program_driver still speaks.
    test('encodes exactly the bytes the deployed driver speaks', () {
      expect(
        jsonEncode(
          encodeProgramMessage(
            const Reported<Printed, ExecResult>(
              Printed(Channel.stdout, 'out\n'),
            ),
            encodePrinted,
            encodeExecResult,
          ),
        ),
        '{"kind":"reported","progress":'
        '{"kind":"printed","channel":"stdout","text":"out\\n"}}',
      );
      expect(
        jsonEncode(
          encodeProgramMessage(
            Finished<Printed, ExecResult>(
              Ran(const Exited(0, stdout: 'out\n', stderr: 'err\n')),
            ),
            encodePrinted,
            encodeExecResult,
          ),
        ),
        '{"kind":"finished","outcome":{"kind":"ran","output":'
        '{"kind":"exited","exitCode":0,"stdout":"out\\n","stderr":"err\\n"}}}',
      );
      expect(
        jsonEncode(
          encodeProgramMessage(
            Finished<Printed, ExecResult>(
              Ran(const Killed('timed out after 5s', stdout: '', stderr: '')),
            ),
            encodePrinted,
            encodeExecResult,
          ),
        ),
        '{"kind":"finished","outcome":{"kind":"ran","output":'
        '{"kind":"killed","why":"timed out after 5s","stdout":"","stderr":""}}}',
      );
    });
  });
}
