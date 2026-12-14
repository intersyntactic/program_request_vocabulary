# is_program_request_vocabulary

Starting programs by name.

- `ProgramName` is a program this machine can start, such as `git`: named,
  never located, so the machine's driver decides which file that name runs.
  `ProgramName.parse` returns null for a path (anything holding `/`, `\` or
  `:`), a blank, `.`, `..`, whitespace or a NUL.
- `Args` is what a started program is given: its arguments, optional stdin,
  and the folder it runs in.
- `ProgramRequest` is what the airlock asks the program driver to do: run a
  program (`RunProgramRequest`), or say which are installed
  (`ListInstalledProgramsRequest`).
- `ExecResult` is what a program did once it started: it `Exited`, or the
  driver `Killed` it.
- `RunsPrograms` and `ListsInstalledPrograms` are the driver interfaces.
  `RunsPrograms` returns an `Outcome`, from `is_outcome_vocabulary`, and
  reports each `Printed` line as the program prints it.

`ProgramName`, `Args` and `ExecResult` each carry themselves as JSON with
`toJson` and `fromJson`, which takes a checked_json `JsonValue`, so
`ExecResult.fromJson` is `Outcome.fromJson`'s output decoder as it stands.
A refusal is a `JsonFieldException` naming the path and what was wanted,
never the value refused. A key a `fromJson` doesn't read is refused and
counted, so a misspelt field is an error, not a field silently missing.
`Printed` and `ProgramRequest` have no JSON.

It holds types and does nothing, and depends only on `dart:core`,
`checked_json` and other vocabularies.
