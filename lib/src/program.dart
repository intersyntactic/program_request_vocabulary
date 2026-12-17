import 'package:checked_json/checked_json.dart';
import 'package:is_outcome_vocabulary/is_outcome_vocabulary.dart';
import 'package:is_relative_path_vocabulary/is_relative_path_vocabulary.dart';

/// A program this machine can start, by name, such as `git`: named, never
/// located, so the machine's driver decides which file that name runs.
final class ProgramName {
  const ProgramName._(this.value);

  /// [raw] as a program's name, or null when it is blank, holds
  /// whitespace (`git status` is `git` with an argument) or a NUL, holds a
  /// `/`, `\` or `:` (`/bin/sh`, and on Windows `..\x.exe` and `C:x`, are
  /// paths, which an executor runs as that file), is `.` or `..`, or holds
  /// text JSON may not carry (see [isInterchangeText]).
  static ProgramName? parse(String raw) =>
      raw.isEmpty ||
          raw == '.' ||
          raw == '..' ||
          raw.contains('/') ||
          raw.contains(r'\') ||
          raw.contains(':') ||
          raw.contains('\u0000') ||
          raw.contains(RegExp(r'\s')) ||
          !isInterchangeText(raw)
      ? null
      : ProgramName._(raw);

  final String value;

  /// The name as a JSON string.
  String toJson() => value;

  /// [json] as a program's name, or a [JsonFieldException] at its path
  /// when it is not a string or breaks [parse]'s rule.
  factory ProgramName.fromJson(JsonValue json) =>
      json.asParsed(parse, const WantedPhrase('a program name'));

  @override
  bool operator ==(Object other) =>
      other is ProgramName && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

/// What a started program is given. How long it may run, and when it is
/// killed, is the driver's to decide. It holds only text JSON may carry, so
/// what a program is given can always be written down.
final class Args {
  Args._(List<String> args, {required this.stdin, required this.inFolder})
    : args = List.unmodifiable(args);

  /// A copy of [args], with [stdin] and [inFolder], or null when an argument
  /// or [stdin] holds a lone surrogate or a noncharacter (see
  /// [isInterchangeText]), since JSON may not carry one. A [RelativePath]
  /// never holds one.
  static Args? parse(
    List<String> args, {
    String? stdin,
    RelativePath inFolder = RelativePath.root,
  }) => [...args, ?stdin].every(isInterchangeText)
      ? Args._(args, stdin: stdin, inFolder: inFolder)
      : null;

  /// Unmodifiable.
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
  /// is a [JsonFieldException], as is a value that is not an object.
  factory Args.fromJson(JsonValue json) => json.asObject().strictly(
    (r) => Args._(
      r.strings('args'),
      stdin: r.stringOrNull('stdin'),
      inFolder:
          r.parsedOrNull(
            'inFolder',
            RelativePath.parse,
            const WantedPhrase('a normalised relative path'),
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
sealed class RunResult {
  const RunResult({required this.stdout, required this.stderr});

  final String stdout;
  final String stderr;

  /// A `kind` of `exited` or `killed`, then the case's fields.
  ///
  /// Throws a [JsonFieldException] at `stdout`, `stderr` or `why` when that
  /// text holds a lone surrogate or a noncharacter (U+FDD0 to U+FDEF,
  /// U+xFFFE, U+xFFFF), since JSON may not carry one. A program can print a
  /// noncharacter, and by then it has run, so the driver that builds this
  /// result replaces each such character with U+FFFD first, in every
  /// [Printed] it reports too. This type never changes text itself.
  JsonObject toJson() => switch (this) {
    Exited(:final exitCode) => .of({
      'kind': _RunResultKind.exited.name,
      'exitCode': exitCode,
      'stdout': stdout,
      'stderr': stderr,
    }),
    Killed(:final why) => .of({
      'kind': _RunResultKind.killed.name,
      'why': why,
      'stdout': stdout,
      'stderr': stderr,
    }),
  };

  /// [json] as a result; a `kind` it doesn't know, or a key that case
  /// doesn't read, is a [JsonFieldException], as is a value that is not an
  /// object, [JsonNull] included.
  factory RunResult.fromJson(JsonValue json) => json.asObject().strictly(
    (r) => switch (r.oneOf('kind', _RunResultKind.values, (k) => k.name)) {
      _RunResultKind.exited => Exited(
        r.integer('exitCode'),
        stdout: r.string('stdout'),
        stderr: r.string('stderr'),
      ),
      _RunResultKind.killed => Killed(
        r.string('why'),
        stdout: r.string('stdout'),
        stderr: r.string('stderr'),
      ),
    },
  );
}

/// Which case an [RunResult]'s JSON holds; its name is the `kind`.
enum _RunResultKind { exited, killed }

/// It ended by itself, with [exitCode].
final class Exited extends RunResult {
  const Exited(this.exitCode, {required super.stdout, required super.stderr});

  final int exitCode;
}

/// The driver killed it, because [why], such as `timed out after 600s`; it
/// has no exit code.
final class Killed extends RunResult {
  const Killed(this.why, {required super.stdout, required super.stderr});

  final String why;
}
