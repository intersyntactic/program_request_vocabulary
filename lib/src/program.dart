import 'package:checked_json/checked_json.dart';
import 'package:is_outcome_vocabulary/is_outcome_vocabulary.dart';
import 'package:is_relative_path_vocabulary/is_relative_path_vocabulary.dart';

/// A program this machine can start, by name, such as `git`: named, never
/// located, so the machine's driver decides which file that name runs.
final class ProgramName {
  const ProgramName._(this.value);

  /// [raw] as a program's name, or null when it is blank, holds
  /// whitespace (`git status` is `git` with an argument) or a NUL, holds a
  /// `/` (`/bin/sh`, `../../x` would be a path, which an executor runs as
  /// that file), or is `.` or `..`.
  static ProgramName? parse(String raw) =>
      raw.isEmpty ||
          raw == '.' ||
          raw == '..' ||
          raw.contains('/') ||
          raw.contains('\u0000') ||
          raw.contains(RegExp(r'\s'))
      ? null
      : ProgramName._(raw);

  final String value;

  /// The name as a JSON string.
  String toJson() => value;

  /// [json] as a program's name, or a [FormatException] when it is not a
  /// string or breaks [parse]'s rule.
  factory ProgramName.fromJson(Object? json) => switch (json) {
    final String raw =>
      parse(raw) ?? (throw FormatException('not a program name: $raw')),
    _ => throw FormatException('a program name is a string, not $json'),
  };

  @override
  bool operator ==(Object other) =>
      other is ProgramName && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

/// What a started program is given. How long it may run, and when it is
/// killed, is the driver's to decide.
final class Args {
  const Args(this.args, {this.stdin, this.inFolder = RelativePath.root});

  final List<String> args;

  /// Written to the program's stdin, then closed. Null: stdin is closed at
  /// once.
  final String? stdin;

  /// The folder it runs in, relative to the driver's root. Whether this may
  /// leave that root is the operator's choice, enforced by the driver.
  final RelativePath inFolder;

  /// `stdin` is written even when null.
  JsonObject toJson() =>
      .of({'args': args, 'stdin': stdin, 'inFolder': inFolder.toJson()});

  /// [json] as what a program is given; a missing `inFolder` is the root.
  /// A key it doesn't read, or an `inFolder` not already in normal form,
  /// is a [JsonFieldException].
  factory Args.fromJson(Object? json) => _object(json, 'args').strictly(
    (r) => Args(
      r.strings('args'),
      stdin: r.stringOrNull('stdin'),
      inFolder:
          r.parsedOrNull(
            'inFolder',
            RelativePath.parse,
            'a normalised relative path',
          ) ??
          RelativePath.root,
    ),
  );
}

/// What the airlock asks the program driver to do.
sealed class ProgramRequest {
  const ProgramRequest();
}

/// Run [program] with [args].
final class RunProgramRequest extends ProgramRequest {
  const RunProgramRequest(this.program, this.args);

  final ProgramName program;
  final Args args;
}

/// Say which programs are installed.
final class ListInstalledProgramsRequest extends ProgramRequest {
  const ListInstalledProgramsRequest();
}

/// What a program did once it started: it [Exited], or it was [Killed].
///
/// One that never started is [NothingRan], with its own reason, so there is
/// no such case here.
sealed class ExecResult {
  const ExecResult({required this.stdout, required this.stderr});

  final String stdout;
  final String stderr;

  /// A `kind` of `exited` or `killed`, then the case's fields.
  JsonObject toJson() => switch (this) {
    Exited(:final exitCode) => .of({
      'kind': _ExecResultKind.exited.name,
      'exitCode': exitCode,
      'stdout': stdout,
      'stderr': stderr,
    }),
    Killed(:final why) => .of({
      'kind': _ExecResultKind.killed.name,
      'why': why,
      'stdout': stdout,
      'stderr': stderr,
    }),
  };

  /// [json] as a result; a `kind` it doesn't know, or a key that case
  /// doesn't read, is a [JsonFieldException].
  factory ExecResult.fromJson(Object? json) =>
      _object(json, 'an exec result').strictly(
        (r) => switch (r.oneOf('kind', _ExecResultKind.values, (k) => k.name)) {
          _ExecResultKind.exited => Exited(
            r.integer('exitCode'),
            stdout: r.string('stdout'),
            stderr: r.string('stderr'),
          ),
          _ExecResultKind.killed => Killed(
            r.string('why'),
            stdout: r.string('stdout'),
            stderr: r.string('stderr'),
          ),
        },
      );
}

/// Which case an [ExecResult]'s JSON holds; its name is the `kind`.
enum _ExecResultKind { exited, killed }

/// [json] as a JSON object, or a [FormatException] saying it should have
/// been [what].
JsonObject _object(Object? json, String what) =>
    JsonObject.parse(json) ?? (throw FormatException('not $what: $json'));

/// It ended by itself, with [exitCode].
final class Exited extends ExecResult {
  const Exited(this.exitCode, {required super.stdout, required super.stderr});

  final int exitCode;
}

/// The driver killed it, because [why], such as `timed out after 600s`; it
/// has no exit code.
final class Killed extends ExecResult {
  const Killed(this.why, {required super.stdout, required super.stderr});

  final String why;
}
