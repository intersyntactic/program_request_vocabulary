import 'package:is_outcome_vocabulary/is_outcome_vocabulary.dart';

import 'printed.dart';
import 'program.dart';

/// Runs a program as a process from start to exit (or kill), sending its
/// stdout where [route] says, and reporting each [Printed] to [report] as
/// it prints it when [route] is [StdoutToOutcome]. It is killed after
/// [timeLimit], clamped to the driver's own bounds, or after the driver's
/// default when [timeLimit] is null. [route] and [timeLimit] come from the
/// flight director's allow, never from [args].
abstract interface class RunsPrograms {
  Future<Outcome<RunResult>> runProgram(
    ProgramName program,
    Args args, {
    required StdoutRoute route,
    required RunTimeLimit? timeLimit,
    required void Function(Printed printed) report,
  });
}

/// Says which programs this machine has, so loop_launcher can check a
/// trajectory's rules against the machine before it starts. Not an action
/// a driver carries out: it is asked before anything is decided, and
/// changes nothing.
abstract interface class ListsInstalledPrograms {
  /// The programs a [RunsPrograms] here would find by name.
  Future<Set<ProgramName>> installedPrograms();
}
