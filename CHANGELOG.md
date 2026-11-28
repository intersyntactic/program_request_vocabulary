# Changelog

## 0.1.0

- `ProgramName`, `Args`, `ProgramRequest` (`RunProgramRequest`,
  `ListInstalledProgramsRequest`) and `ExecResult` (`Exited`, `Killed`),
  with their encode / decode functions (including `ProgramToRun` and the
  program-name set), and the `RunsPrograms` and `ListsInstalledPrograms`
  driver interfaces, moved unchanged from `is_effects` 0.20.0, JSON
  unchanged.
- `RunsPrograms` no longer implements `CarriesOutActions`, which is gone.
- `Printed` and `Channel`, from `is_effects`' `Progress`, are here with
  `encodePrinted` / `decodePrinted`, the same JSON as before.
  `RunsPrograms.runProgram` takes `void Function(Printed printed) report`
  in place of `Report`, so a program driver can only report a printed
  line. `Outcome` and `ProgramMessage<P, O>` are in
  `is_outcome_vocabulary`.
