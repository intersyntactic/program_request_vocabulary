# Changelog

## 0.1.0

- `ProgramName`, `Args`, `ProgramRequest` (`RunProgramRequest`,
  `ListInstalledProgramsRequest`) and `ExecResult` (`Exited`, `Killed`),
  with their encode / decode functions (including `ProgramToRun` and the
  program-name set), and the `RunsPrograms` and `ListsInstalledPrograms`
  driver interfaces, moved unchanged from `is_effects` 0.20.0, JSON
  unchanged.
- `RunsPrograms` no longer implements `CarriesOutActions`, which is gone.
  `Progress`, `Report` and `ProgramMessage` are in
  `is_action_outcome_vocabulary`.
