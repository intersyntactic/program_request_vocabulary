# is_program_request_vocabulary

Starting programs by name.

- `ProgramName` is a program this machine can start, such as `git`: named,
  never located, so the machine's driver decides which file that name runs.
  `ProgramName.parse` returns null for a path, a blank, `.`, `..`,
  whitespace or a NUL.
- `Args` is what a started program is given: its arguments, optional stdin,
  and the folder it runs in.
- `ProgramRequest` is what the airlock asks the program driver to do: run a
  program (`RunProgramRequest`), or say which are installed
  (`ListInstalledProgramsRequest`).
- `ExecResult` is what a program did once it started: it `Exited`, or the
  driver `Killed` it.
- `RunsPrograms` and `ListsInstalledPrograms` are the driver interfaces.
  `RunsPrograms` returns an `Outcome`, from `is_outcome_vocabulary`, and
  reports each `Printed` line as the program prints it. Across a wire the
  lines and then the outcome travel as `ProgramMessage<Printed,
  ExecResult>`, also from `is_outcome_vocabulary`.

`encodeX` / `decodeX` carry each type as JSON. A decode throws a
`FormatException` naming the field.

It holds types and does nothing, and depends only on `dart:core` and other
vocabularies.
