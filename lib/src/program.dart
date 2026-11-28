import 'package:is_action_outcome_vocabulary/is_action_outcome_vocabulary.dart';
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
}

/// What the airlock asks the program driver to do.
sealed class ProgramRequest {
  const ProgramRequest();
}

/// Run [program] with [args]; the answer is a line per [ProgramMessage].
final class RunProgramRequest extends ProgramRequest {
  const RunProgramRequest(this.program, this.args);

  final ProgramName program;
  final Args args;
}

/// Say which programs are installed; the answer is one line, their names
/// as a sorted JSON list.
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
}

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
