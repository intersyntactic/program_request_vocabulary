import 'package:is_relative_path_vocabulary/is_relative_path_vocabulary.dart';

import 'printed.dart';
import 'program.dart';

/// [json] as a `Map<String, Object?>`, or a [FormatException] naming
/// [field].
Map<String, Object?> _object(Object? json, String field) => switch (json) {
  final Map<String, Object?> map => map,
  _ => throw FormatException('$field: not an object'),
};

/// [json] as a [String], or a [FormatException] naming [field].
String _string(Object? json, String field) => switch (json) {
  final String s => s,
  _ => throw FormatException('$field: not a string'),
};

/// [json] as an [int], or a [FormatException] naming [field].
int _int(Object? json, String field) => switch (json) {
  final int n => n,
  _ => throw FormatException('$field: not an int'),
};

// Printed: keeps the `kind` it had as a case of is_effects' Progress, so a
// deployed program_driver's lines read the same.

Object? encodePrinted(Printed printed) => {
  'kind': 'printed',
  'channel': printed.channel.name,
  'text': printed.text,
};

Printed decodePrinted(Object? json, [String field = 'printed']) {
  final map = _object(json, field);
  // wire-ok: this is the wire; decodeX pairs with encodeX above
  if (map['kind'] != 'printed') {
    throw FormatException('$field.kind: not "printed" (${map['kind']})');
  }
  // wire-ok: this is the wire; decodeX pairs with encodeX above
  final channel = switch (map['channel']) {
    'stdout' => Channel.stdout,
    'stderr' => Channel.stderr,
    final other => throw FormatException(
      '$field.channel: not "stdout" or "stderr" ($other)',
    ),
  };
  return Printed(channel, _string(map['text'], '$field.text'));
}

// ProgramName

Object? encodeProgramName(ProgramName name) => name.value;

ProgramName decodeProgramName(Object? json, [String field = 'program']) {
  final raw = _string(json, field);
  return ProgramName.parse(raw) ??
      (throw FormatException('$field: not a program name ($raw)'));
}

/// [names] as a sorted list, so one set always encodes to the same bytes.
Object? encodeProgramNames(Set<ProgramName> names) =>
    [for (final name in names) name.value]..sort();

/// A list of program names read back as a set, or a [FormatException]
/// naming [field] for a non-list, an invalid name or a duplicate, which
/// only a broken sender writes.
Set<ProgramName> decodeProgramNames(Object? json, [String field = 'programs']) {
  final raw = switch (json) {
    final List<Object?> list => list,
    _ => throw FormatException('$field: not a list'),
  };
  final names = <ProgramName>{};
  for (final (i, item) in raw.indexed) {
    final name = decodeProgramName(item, '$field[$i]');
    if (!names.add(name)) {
      throw FormatException('$field[$i]: $name is listed twice');
    }
  }
  return names;
}

// Args

Object? encodeArgs(Args args) => {
  'args': args.args,
  'stdin': args.stdin,
  'inFolder': encodeRelativePath(args.inFolder),
};

Args decodeArgs(Object? json, [String field = 'args']) {
  final map = _object(json, field);
  final rawArgs = switch (map['args']) {
    final List<Object?> list => list,
    _ => throw FormatException('$field.args: not a list'),
  };
  return Args(
    [for (final (i, a) in rawArgs.indexed) _string(a, '$field.args[$i]')],
    stdin: switch (map['stdin']) {
      null => null,
      final String s => s,
      _ => throw FormatException('$field.stdin: not a string'),
    },
    inFolder: map.containsKey('inFolder')
        ? decodeRelativePath(map['inFolder'], '$field.inFolder')
        : RelativePath.root,
  );
}

// ExecResult

Object? encodeExecResult(ExecResult result) => switch (result) {
  Exited(:final exitCode, :final stdout, :final stderr) => {
    'kind': 'exited',
    'exitCode': exitCode,
    'stdout': stdout,
    'stderr': stderr,
  },
  Killed(:final why, :final stdout, :final stderr) => {
    'kind': 'killed',
    'why': why,
    'stdout': stdout,
    'stderr': stderr,
  },
};

ExecResult decodeExecResult(Object? json, [String field = 'execResult']) {
  final map = _object(json, field);
  final stdout = _string(map['stdout'], '$field.stdout');
  final stderr = _string(map['stderr'], '$field.stderr');
  // wire-ok: this is the wire; decodeX pairs with encodeX above
  return switch (map['kind']) {
    'exited' => Exited(
      _int(map['exitCode'], '$field.exitCode'),
      stdout: stdout,
      stderr: stderr,
    ),
    'killed' => Killed(
      _string(map['why'], '$field.why'),
      stdout: stdout,
      stderr: stderr,
    ),
    final other => throw FormatException(
      '$field.kind: not "exited" or "killed" ($other)',
    ),
  };
}

// ProgramToRun: what RunsPrograms.runProgram is given

Object? encodeProgramToRun(ProgramName program, Args args) => {
  'program': encodeProgramName(program),
  'args': encodeArgs(args),
};

(ProgramName, Args) decodeProgramToRun(
  Object? json, [
  String field = 'programToRun',
]) {
  final map = _object(json, field);
  return (
    decodeProgramName(map['program'], '$field.program'),
    decodeArgs(map['args'], '$field.args'),
  );
}

// ProgramRequest

Object? encodeProgramRequest(ProgramRequest request) => switch (request) {
  RunProgramRequest(:final program, :final args) => {
    'kind': 'run',
    'programToRun': encodeProgramToRun(program, args),
  },
  ListInstalledProgramsRequest() => {'kind': 'list'},
};

ProgramRequest decodeProgramRequest(
  Object? json, [
  String field = 'programRequest',
]) {
  final map = _object(json, field);
  // wire-ok: this is the wire; decodeX pairs with encodeX above
  return switch (map['kind']) {
    'run' => switch (decodeProgramToRun(
      map['programToRun'],
      '$field.programToRun',
    )) {
      (final program, final args) => RunProgramRequest(program, args),
    },
    'list' => const ListInstalledProgramsRequest(),
    final other => throw FormatException(
      '$field.kind: not "run" or "list" ($other)',
    ),
  };
}
