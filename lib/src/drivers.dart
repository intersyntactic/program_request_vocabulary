import 'package:is_action_outcome_vocabulary/is_action_outcome_vocabulary.dart';

import 'program.dart';

/// Runs a program as a process from start to exit (or kill), reporting what
/// it prints as it prints it. How long it may run, and when it is killed,
/// is the driver's.
abstract interface class RunsPrograms {
  Future<Outcome<ExecResult>> runProgram(
    ProgramName program,
    Args args, {
    required Report report,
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
