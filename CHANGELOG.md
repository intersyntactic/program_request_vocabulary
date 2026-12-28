# Changelog

## 0.9.0

- **Breaking:** on `is_outcome_vocabulary` ^0.6.0, whose `WhatWouldFixIt`
  has a fourth case, `getApproval`. `RunsPrograms.runProgram` returns its
  `Outcome`, so a switch over that enum must handle the new case.
- **Breaking:** `MediaType` moves to the new package `is_media_type`
  ^0.1.0, unchanged and shared with is_web_request_vocabulary. Import it
  from there; this package no longer exports it. The JSON is the same.

## 0.8.1

- **Breaking, released as a patch:** nothing on 0.8.0 is deployed, and
  every consumer depends on ^0.8.0. A built file's media type is the
  flight rule's to set, never the model's.
  `StdoutToBuiltFile.upTo(mostBytes, contentType)` takes a required
  `MediaType`, written as `contentType` in its JSON, and `BuiltFileSaved`
  carries the same `contentType`, so the outcome records what the file is.
- `MediaType`: a checked `type/subtype` with optional parameters, in the
  same grammar as is_web_request_vocabulary's `ContentType`, built with
  `parse` (null for anything else).

## 0.8.0

- **Breaking:** `Args.stdin` is a `StdinSource`: `NoStdin`, `TextStdin`
  (built by `parse`, null for text JSON may not carry) or
  `FetchedFileStdin`, the file the web driver fetched, named by its sha256
  as an `ObjectId`. No case is a path. Its JSON is an object with a `kind`.
- `StdoutRoute`, the flight director's to set on its allow and never in
  `Args`: `StdoutToOutcome` (as before), `StdoutToBuiltFile` (up to
  `mostBytes`, kept as a file named by its sha256, only on exit 0) or
  `StdoutToTextWindow` (one line answering a `TextWindow` of up to
  `mostChars`). Caps are built with `upTo`, null below 1.
- `RunTimeLimit`, a positive whole number of seconds, built with `of`.
- **Breaking:** `RunsPrograms.runProgram` takes a required `route` and
  `timeLimit` (null for the driver's default).
- **Breaking:** `RunResult` has no `stdout` or `stderr`. `Exited` and
  `Killed` carry `output`, an `Output` record of both streams, or null when
  both were withheld: a run that sent stdout to a built file or a text
  window and ended any other way. Such a run's raw text never reaches a
  result.
- New results: `BuiltFileSaved` (the sha256 and byte count, never the
  bytes), `TextWindowRead` (a `TextWindow` counted in code points, and the
  `ProgramRelease` that answered), neither with stderr, and
  `ProgramRefused` (a
  `RefusalIdentifier`, an optional line from 1, and the release, whose
  version is at most 64 characters).
  `TextWindowRead.readProgramLine` and `ProgramRefused.readProgramLine`
  read a program's one-line answer, and `toProgramLine` writes it.
- On `is_content_id` ^0.2.1.

## 0.7.1

- `ProgramsFolder` and `AbsoluteProgramPath` move here from the flight
  director's entries, so the take loop can announce a driver's programs
  folder. Both are absolute, normalised paths JSON can carry, built by `parse`
  (null for anything else) and read by `fromJson`; `ProgramsFolder.fileFor`
  names a program's file in it.
- On `is_relative_path_vocabulary` ^0.2.2, whose `RelativePath` refuses a
  noncharacter itself, so `Args.parse` no longer checks `inFolder`. What
  `Args` can hold is unchanged.

## 0.7.0

- **Breaking:** `Args` is built with `Args.parse`, which returns null when an
  argument, `stdin` or `inFolder` holds a lone surrogate or a noncharacter.
  The public const constructor is gone: `const Args(['status'])` becomes
  `Args.parse(['status'])!`. `Args.toJson` no longer throws for such text.
- **Breaking:** `Args` keeps an unmodifiable copy of its arguments.
- **Breaking:** `ProgramName.parse` returns null for a name holding a lone
  surrogate or a noncharacter.
- On `checked_json` ^0.7.5, which exports `isInterchangeText`.
- The JSON is unchanged, and `fromJson` accepts what it did before.

## 0.6.0

- **Breaking:** on `checked_json` ^0.7.1 and `is_outcome_vocabulary`
  ^0.5.0.
- **Breaking:** `RunResult.toJson` throws a `JsonFieldException` at
  `stdout`, `stderr` or `why` when that text holds a lone surrogate or a
  noncharacter, and `Args.toJson` does the same at an argument or `stdin`.
  A program can print a noncharacter, so the driver building its result
  replaces each such character in its output with U+FFFD first; arguments
  and `stdin` are a request, and are refused.
- Encoded keys come out sorted: `Exited` writes
  `{"exitCode":…,"kind":"exited","stderr":…,"stdout":…}`.

## 0.5.0

- **Breaking:** `ExecResult` is renamed `RunResult`, the output of running a
  program. `Exited` and `Killed` are unchanged, and so is the JSON: `kind`
  is still `exited` or `killed`.

## 0.4.2

- `ProgramName.parse` also refuses a name holding `\` or `:`, so a Windows
  path (`..\x.exe`, `C:x`, `\\server\share\x.exe`) is never taken for a
  name. No real program name holds either character.

## 0.4.1

- On `is_outcome_vocabulary` ^0.4.0, so the `Outcome` that
  `RunsPrograms.runProgram` returns may carry a `whatWouldFixIt` on
  `NothingRan` and `StoppedPartway`. Code that implements or calls
  `RunsPrograms` compiles unchanged.

## 0.4.0

- **Breaking:** on `checked_json` ^0.6.0 and `is_outcome_vocabulary`
  ^0.3.0 (and `is_relative_path_vocabulary` ^0.2.1).
- **Breaking:** `ProgramName.fromJson`, `Args.fromJson` and
  `ExecResult.fromJson` take a `JsonValue`, so `ExecResult.fromJson` is
  `Outcome.fromJson`'s output decoder as it stands, and a refusal names the
  whole path it was reached by (`output.kind`). Wrap a plain decoded value
  with `JsonValue.parse`.
- **Breaking:** every refusal is a `JsonFieldException` that names what was
  wanted and never repeats the value refused. A value that is not an object,
  `JsonNull` included, is refused as not an object; a key a decoder doesn't
  read is counted, not named.

## 0.3.0

- **Breaking:** on `is_outcome_vocabulary` ^0.2.0, so the `Outcome` that
  `RunsPrograms.runProgram` returns is 0.2.0's. Nothing else changes.

## 0.2.0

- **Breaking:** every `encodeX` / `decodeX` function is gone.
  `ProgramName`, `Args` and `ExecResult` have their own `toJson` and
  `fromJson`, writing the same JSON as before.
- **Breaking:** `fromJson` refuses a key it doesn't read, so JSON with an
  extra or misspelt field that 0.1.0 accepted is now a `FormatException`.
- **Breaking:** the program-driver socket's JSON is gone: `Printed`,
  `ProgramRequest`, `ProgramToRun` and the program-name set have no
  encoding here. The logbook replaces that socket.
- **Breaking:** `Args.fromJson` refuses an `inFolder` not already in
  normal form, such as `/a`, `a/./b` or `a/`. Every writer has only ever
  written the normalised form.
- Depends on `checked_json` and `is_relative_path_vocabulary` ^0.2.0.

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
