import 'dart:convert';

import 'package:checked_json/checked_json.dart';
import 'package:is_content_id/is_content_id.dart';
import 'package:is_media_type/is_media_type.dart';
import 'package:is_outcome_vocabulary/is_outcome_vocabulary.dart';
import 'package:is_relative_path_vocabulary/is_relative_path_vocabulary.dart';

import 'printed.dart';
import 'program_answers.dart';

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

/// What the program driver writes to a started program's stdin: [NoStdin],
/// [TextStdin] or [FetchedFileStdin]. None of them is a path: a program
/// never learns where a file lives, or its name.
sealed class StdinSource {
  const StdinSource();

  /// A `kind` of `none`, `text` or `fetchedFile`, then the case's field.
  JsonObject toJson() => switch (this) {
    NoStdin() => .of({'kind': _StdinKind.none.name}),
    TextStdin(:final text) => .of({'kind': _StdinKind.text.name, 'text': text}),
    FetchedFileStdin(:final file) => .of({
      'kind': _StdinKind.fetchedFile.name,
      'sha256': file.hex,
    }),
  };

  /// [json] as a stdin source. A `kind` it doesn't know, a key that case
  /// doesn't read, text JSON may not carry, or a `sha256` that is not one
  /// in lower-case hex is a [JsonFieldException], as is a value that is not
  /// an object.
  factory StdinSource.fromJson(JsonValue json) => json.asObject().strictly(
    (r) => switch (r.oneOf('kind', _StdinKind.values, (k) => k.name)) {
      _StdinKind.none => const NoStdin(),
      _StdinKind.text => r.parsed(
        'text',
        TextStdin.parse,
        const WantedPhrase('text JSON may carry'),
      ),
      _StdinKind.fetchedFile => FetchedFileStdin(
        r.parsed('sha256', ObjectId.parse, _sha256Wanted),
      ),
    },
  );
}

/// Which case a [StdinSource]'s JSON holds; its name is the `kind`.
enum _StdinKind { none, text, fetchedFile }

const _sha256Wanted = WantedPhrase('a sha256 in lower-case hex');

/// Stdin is closed at once.
final class NoStdin extends StdinSource {
  const NoStdin();
}

/// [text] is written to stdin, then stdin is closed.
final class TextStdin extends StdinSource {
  const TextStdin._(this.text);

  /// [text] as stdin, or null when it holds a lone surrogate or a
  /// noncharacter (see [isInterchangeText]), since JSON may not carry one.
  static TextStdin? parse(String text) =>
      isInterchangeText(text) ? TextStdin._(text) : null;

  final String text;
}

/// The file the web driver fetched for this trajectory whose sha256 is
/// [file] is written to stdin, then stdin is closed.
///
/// The program driver opens the file in the fetched folder of the suit the
/// run is in, never following a link, and hashes all of its bytes before
/// the program reads any of them. When the hash is not [file], or there is
/// no such file, the program is never started. So a program reads only
/// bytes whose hash is the one the flight director allowed, and never
/// learns the hash or where the file was.
final class FetchedFileStdin extends StdinSource {
  const FetchedFileStdin(this.file);

  final ObjectId file;
}

/// Where a started program's stdout goes, as the flight rule's row decides
/// it and the flight director's allow carries it to the program driver.
/// Never the model's to choose, so it is not in [Args].
///
/// For [StdoutToBuiltFile] and [StdoutToTextWindow], nothing the program
/// prints on either stream reaches a [Printed] or a result as text: stdout
/// becomes the file or the window, and stderr is read only as a
/// [ProgramRefused]. Only shapes this vocabulary defines reach the
/// outcome, so a program that crashes cannot echo its input there.
sealed class StdoutRoute {
  const StdoutRoute();

  /// A `kind` of `outcome`, `builtFile` or `textWindow`, then that case's
  /// cap.
  JsonObject toJson() => switch (this) {
    StdoutToOutcome() => .of({'kind': _StdoutRouteKind.outcome.name}),
    StdoutToBuiltFile(:final mostBytes, :final contentType) => .of({
      'kind': _StdoutRouteKind.builtFile.name,
      'mostBytes': mostBytes,
      'contentType': contentType.toJson(),
    }),
    StdoutToTextWindow(:final mostChars) => .of({
      'kind': _StdoutRouteKind.textWindow.name,
      'mostChars': mostChars,
    }),
  };

  /// [json] as a route. A `kind` it doesn't know, a key that case doesn't
  /// read (a `mostBytes` on `textWindow`, say), a cap below 1, or a
  /// `contentType` that is not a media type is a
  /// [JsonFieldException] at its path, as is a value that is not an object.
  factory StdoutRoute.fromJson(JsonValue json) => json.asObject().strictly(
    (r) => switch (r.oneOf('kind', _StdoutRouteKind.values, (k) => k.name)) {
      _StdoutRouteKind.outcome => const StdoutToOutcome(),
      _StdoutRouteKind.builtFile => StdoutToBuiltFile._(
        _countOfAtLeast(1, r.value('mostBytes')),
        MediaType.fromJson(r.value('contentType')),
      ),
      _StdoutRouteKind.textWindow => StdoutToTextWindow._(
        _countOfAtLeast(1, r.value('mostChars')),
      ),
    },
  );
}

/// Which case a [StdoutRoute]'s JSON holds; its name is the `kind`.
enum _StdoutRouteKind { outcome, builtFile, textWindow }

/// Into the [RunResult] as text, with stderr, and into each [Printed] as
/// the program prints it.
final class StdoutToOutcome extends StdoutRoute {
  const StdoutToOutcome();
}

/// Into a new file in the built folder of the suit the run is in, which
/// the web driver may send.
///
/// The program driver writes it as the program prints, up to [mostBytes],
/// and keeps it only when the program exits with code 0 within that: then
/// the file is named by its sha256 and the result is [BuiltFileSaved]. On
/// any other end, or past [mostBytes], the driver deletes what it wrote,
/// so no partial file, and nothing a refusing program prints, can become
/// one; a refusal is read from stderr as a [ProgramRefused].
///
/// [contentType] is what the file is, set by the flight rule's row with the
/// rest of the route, never by the model. The driver records it on
/// [BuiltFileSaved], and a file is sent only as that type.
final class StdoutToBuiltFile extends StdoutRoute {
  const StdoutToBuiltFile._(this.mostBytes, this.contentType);

  /// A route to a built file of at most [mostBytes], kept as [contentType],
  /// or null when [mostBytes] is less than 1.
  static StdoutToBuiltFile? upTo(int mostBytes, MediaType contentType) =>
      mostBytes >= 1 ? StdoutToBuiltFile._(mostBytes, contentType) : null;

  final int mostBytes;
  final MediaType contentType;
}

/// Into the result as one [TextWindow] of at most [mostChars] code points,
/// when the program exits with code 0 having printed exactly the line
/// [TextWindowRead.toProgramLine] writes: then the result is
/// [TextWindowRead]. The driver withholds a window longer than [mostChars].
final class StdoutToTextWindow extends StdoutRoute {
  const StdoutToTextWindow._(this.mostChars);

  /// A route to a window of at most [mostChars] code points, or null when
  /// [mostChars] is less than 1.
  static StdoutToTextWindow? upTo(int mostChars) =>
      mostChars >= 1 ? StdoutToTextWindow._(mostChars) : null;

  final int mostChars;
}

/// How long the program driver lets a run go before killing it, as the
/// flight rule's row sets it: a whole number of seconds, at least 1. The
/// driver may clamp it to its own bounds.
final class RunTimeLimit {
  const RunTimeLimit._(this.seconds);

  /// [limit] as a time limit, or null unless it is positive and a whole
  /// number of seconds, so nothing is rounded on the wire.
  static RunTimeLimit? of(Duration limit) =>
      limit > Duration.zero &&
          limit.inMicroseconds % Duration.microsecondsPerSecond == 0
      ? RunTimeLimit._(limit.inSeconds)
      : null;

  final int seconds;

  Duration get duration => Duration(seconds: seconds);

  /// The limit in seconds, as a JSON integer.
  int toJson() => seconds;

  /// [json] as a limit, or a [JsonFieldException] at its path when it is
  /// not an integer of at least 1.
  factory RunTimeLimit.fromJson(JsonValue json) =>
      RunTimeLimit._(_countOfAtLeast(1, json));

  @override
  bool operator ==(Object other) =>
      other is RunTimeLimit && other.seconds == seconds;

  @override
  int get hashCode => seconds.hashCode;

  @override
  String toString() => '${seconds}s';
}

/// What a started program is given. How long it may run, and when it is
/// killed, is the driver's to decide. It holds only text JSON may carry, so
/// what a program is given can always be written down.
final class Args {
  Args._(List<String> args, {required this.stdin, required this.inFolder})
    : args = List.unmodifiable(args);

  /// A copy of [args], with [stdin] and [inFolder], or null
  /// when an argument holds a lone surrogate or a noncharacter (see
  /// [isInterchangeText]), since JSON may not carry one. A [TextStdin] and
  /// a [RelativePath] never hold one.
  static Args? parse(
    List<String> args, {
    StdinSource stdin = const NoStdin(),
    RelativePath inFolder = RelativePath.root,
  }) => args.every(isInterchangeText)
      ? Args._(args, stdin: stdin, inFolder: inFolder)
      : null;

  /// Unmodifiable.
  final List<String> args;

  final StdinSource stdin;

  /// The folder it runs in, relative to the driver's root. Whether this may
  /// leave that root is the operator's choice, enforced by the driver.
  final RelativePath inFolder;

  /// Every key is written, defaults included.
  JsonObject toJson() => .of({
    'args': args,
    'stdin': stdin.toJson(),
    'inFolder': inFolder.toJson(),
  });

  /// [json] as what a program is given; a missing `stdin` is [NoStdin],
  /// and a missing `inFolder` is the root. A key it doesn't read, an `inFolder` not
  /// already in normal form, or a `stdin` [StdinSource.fromJson] refuses
  /// is a [JsonFieldException], as is a value that is not an object.
  factory Args.fromJson(JsonValue json) => json.asObject().strictly(
    (r) => Args._(
      r.strings('args'),
      stdin: switch (r.valueOrNull('stdin')) {
        final stdin? => StdinSource.fromJson(stdin),
        null => const NoStdin(),
      },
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

/// What a program did once it started: it [Exited], it was [Killed], its
/// stdout was kept as a built file ([BuiltFileSaved]), it answered with a
/// window of text ([TextWindowRead]), or it refused ([ProgramRefused]).
///
/// One that never started is [NothingRan], with its own reason, so there is
/// no such case here.
sealed class RunResult {
  const RunResult();

  /// A `kind`, then the case's fields. Withheld output is a JSON null
  /// `stdout` and `stderr`; a [ProgramRefused] with no line has no `line`.
  ///
  /// Throws a [JsonFieldException] at `stdout`, `stderr` or `why` when that
  /// text holds a lone surrogate or a noncharacter (U+FDD0 to U+FDEF,
  /// U+xFFFE, U+xFFFF), since JSON may not carry one. A program can print a
  /// noncharacter, and by then it has run, so the driver that builds this
  /// result replaces each such character with U+FFFD first, in every
  /// [Printed] it reports too. This type never changes text itself.
  JsonObject toJson() => switch (this) {
    Exited(:final exitCode, :final output) => .of({
      'kind': _RunResultKind.exited.name,
      'exitCode': exitCode,
      'stdout': output?.stdout,
      'stderr': output?.stderr,
    }),
    Killed(:final why, :final output) => .of({
      'kind': _RunResultKind.killed.name,
      'why': why,
      'stdout': output?.stdout,
      'stderr': output?.stderr,
    }),
    BuiltFileSaved(:final file, :final byteCount, :final contentType) => .of({
      'kind': _RunResultKind.builtFileSaved.name,
      'sha256': file.hex,
      'byteCount': byteCount,
      'contentType': contentType.toJson(),
    }),
    TextWindowRead(:final window, :final release) => .of({
      'kind': _RunResultKind.textWindowRead.name,
      'window': window.toJson(),
      'release': release.toJson(),
    }),
    ProgramRefused(:final reason, :final line, :final release) => .of({
      'kind': _RunResultKind.programRefused.name,
      'refused': reason.toJson(),
      'line': ?line,
      'release': release.toJson(),
    }),
  };

  /// [json] as a result; a `kind` it doesn't know, a key that case doesn't
  /// read, or a field its type refuses is a [JsonFieldException] at its
  /// path, as is a value that is not an object, [JsonNull] included.
  factory RunResult.fromJson(JsonValue json) => json.asObject().strictly(
    (r) => switch (r.oneOf('kind', _RunResultKind.values, (k) => k.name)) {
      _RunResultKind.exited => Exited(
        r.integer('exitCode'),
        output: _outputOrWithheld(r),
      ),
      _RunResultKind.killed => Killed(
        r.string('why'),
        output: _outputOrWithheld(r),
      ),
      _RunResultKind.builtFileSaved => BuiltFileSaved(
        r.parsed('sha256', ObjectId.parse, _sha256Wanted),
        byteCount: _countOfAtLeast(0, r.value('byteCount')),
        contentType: MediaType.fromJson(r.value('contentType')),
      ),
      _RunResultKind.textWindowRead => TextWindowRead(
        TextWindow.fromJson(r.value('window')),
        release: ProgramRelease.fromJson(r.value('release')),
      ),
      _RunResultKind.programRefused => ProgramRefused._read(r),
    },
  );
}

/// Which case an [RunResult]'s JSON holds; its name is the `kind`.
enum _RunResultKind {
  exited,
  killed,
  builtFileSaved,
  textWindowRead,
  programRefused,
}

/// A program's output: what it printed on stdout and on stderr.
typedef Output = ({String stdout, String stderr});

/// `stdout` and `stderr` as [Output], or null when both are [JsonNull].
/// Both must be present, so a result that forgot one is refused, and one
/// null beside one string is refused at the null.
Output? _outputOrWithheld(RecordingJsonReader r) {
  final stdout = r.value('stdout');
  final stderr = r.value('stderr');
  if (stdout is JsonNull && stderr is JsonNull) return null;
  return (stdout: stdout.asString(), stderr: stderr.asString());
}

/// [json] as an integer of at least [least], 0 or 1.
int _countOfAtLeast(int least, JsonValue json) {
  final count = json.asInteger();
  if (count < least) {
    throw JsonFieldException.at(
      json.path,
      least == 0
          ? const WantedPhrase('an integer of at least 0')
          : const WantedPhrase('an integer of at least 1'),
    );
  }
  return count;
}

/// It ended by itself, with [exitCode]. [output] is what it printed, or
/// null when it was withheld: the run sent stdout to a built file or a
/// text window ([StdoutRoute]), and did not end with that answer or a
/// [ProgramRefused].
final class Exited extends RunResult {
  const Exited(this.exitCode, {required this.output});

  final int exitCode;
  final Output? output;
}

/// The driver killed it, because [why], such as `timed out after 600s`; it
/// has no exit code. [output] is what it printed, or null when it was
/// withheld because the run sent stdout to a built file or a text window.
final class Killed extends RunResult {
  const Killed(this.why, {required this.output});

  final String why;
  final Output? output;
}

/// It exited with code 0, and what it printed on stdout is now the built
/// file whose sha256 is [file], [byteCount] bytes long, in the built folder
/// of the suit it ran in. The bytes themselves are never in a result or the
/// logbook: the web driver sends the file by its hash.
///
/// [contentType] is the [StdoutToBuiltFile.contentType] the run's route
/// set, so the outcome records what the file is. The same bytes can be
/// built under two types, so the type lives here, beside the run that made
/// the file, not with the file.
final class BuiltFileSaved extends RunResult {
  /// Throws an [ArgumentError] when [byteCount] is negative: a driver that
  /// counted the bytes it wrote has a bug.
  BuiltFileSaved(
    this.file, {
    required this.byteCount,
    required this.contentType,
  }) {
    if (byteCount < 0) {
      throw ArgumentError.value(byteCount, 'byteCount', 'is negative');
    }
  }

  final ObjectId file;
  final int byteCount;
  final MediaType contentType;
}

/// It exited with code 0, and its stdout was one line answering [window],
/// from [release]: `{"window":{…},"release":{…}}`, as
/// [TextWindowRead.toProgramLine] writes it.
final class TextWindowRead extends RunResult {
  const TextWindowRead(this.window, {required this.release});

  /// The answer a program printed on [stdout], or null when [stdout] is not
  /// exactly one such line.
  static TextWindowRead? readProgramLine(String stdout) => _readOrNull(
    oneLineOfJson(stdout),
    (json) => json.asObject().strictly(
      (r) => TextWindowRead(
        TextWindow.fromJson(r.value('window')),
        release: ProgramRelease.fromJson(r.value('release')),
      ),
    ),
  );

  final TextWindow window;
  final ProgramRelease release;

  /// The line a program prints on stdout to answer with [window], without
  /// its `\n`.
  String toProgramLine() => jsonEncode(
    JsonObject.of({'window': window.toJson(), 'release': release.toJson()}),
  );
}

/// It exited with a code other than 0, and its stderr was one line
/// refusing the work, because [reason], at [line] of its input when it
/// names one: `{"refused":"…","line":N,"release":{…}}`, as
/// [ProgramRefused.toProgramLine] writes it, with `line` left out when
/// there is none.
///
/// Only a run that sends stdout to a built file or a text window is read
/// this way. A refusal is never a file: such a run's built file is kept
/// only on exit 0, and its stdout is never kept on any other.
final class ProgramRefused extends RunResult {
  /// Throws an [ArgumentError] when [line] is less than 1: lines count
  /// from 1.
  ProgramRefused(this.reason, {required this.line, required this.release}) {
    if (line case final line? when line < 1) {
      throw ArgumentError.value(line, 'line', 'is less than 1');
    }
  }

  /// The refusal a program printed on [stderr], or null when [stderr] is
  /// not exactly one such line.
  static ProgramRefused? readProgramLine(String stderr) => _readOrNull(
    oneLineOfJson(stderr),
    (json) => json.asObject().strictly(_read),
  );

  static ProgramRefused _read(RecordingJsonReader r) => ProgramRefused(
    r.parsed(
      'refused',
      RefusalIdentifier.parse,
      const WantedPhrase('a refusal identifier'),
    ),
    line: switch (r.valueOrNull('line')) {
      final line? => _countOfAtLeast(1, line),
      null => null,
    },
    release: ProgramRelease.fromJson(r.value('release')),
  );

  final RefusalIdentifier reason;
  final int? line;
  final ProgramRelease release;

  /// The line a program prints on stderr to refuse, without its `\n`.
  String toProgramLine() => jsonEncode(
    JsonObject.of({
      'refused': reason.toJson(),
      'line': ?line,
      'release': release.toJson(),
    }),
  );
}

/// What [read] makes of [json], or null when [json] is null or [read]
/// refuses it.
T? _readOrNull<T>(JsonValue? json, T Function(JsonValue json) read) {
  if (json == null) return null;
  try {
    return read(json);
  } on FormatException {
    return null;
  }
}

/// Whether [raw] is an absolute path with no empty, `.` or `..` segment and
/// no trailing `/`, holding no NUL or whitespace and only text JSON may
/// carry.
bool _isCleanAbsolutePath(String raw) =>
    raw.startsWith('/') &&
    !raw.contains('\u0000') &&
    !raw.contains(RegExp(r'\s')) &&
    isInterchangeText(raw) &&
    raw
        .substring(1)
        .split('/')
        .every((segment) => !const {'', '.', '..'}.contains(segment));

/// The folder a program driver starts programs from: the file a run starts
/// is always this folder and the program's name.
final class ProgramsFolder {
  const ProgramsFolder._(this.value);

  /// [raw] as a folder, under the same rules as [AbsoluteProgramPath.parse];
  /// null for anything else.
  static ProgramsFolder? parse(String raw) =>
      _isCleanAbsolutePath(raw) ? ProgramsFolder._(raw) : null;

  /// [json] as a folder, or a [JsonFieldException] at its path when it is
  /// not a string or breaks [parse]'s rule.
  factory ProgramsFolder.fromJson(JsonValue json) =>
      json.asParsed(parse, const WantedPhrase('an absolute programs folder'));

  final String value;

  /// The file [program] names in this folder. A [ProgramName] is one clean
  /// segment, so the result is always a clean path.
  AbsoluteProgramPath fileFor(ProgramName program) =>
      AbsoluteProgramPath._('$value/${program.value}');

  /// The folder as a JSON string.
  String toJson() => value;

  @override
  bool operator ==(Object other) =>
      other is ProgramsFolder && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

/// The file an allowed run starts, as an absolute path. The program driver
/// hands it to its executor as given, so no PATH search picks a different
/// file from the one allowed.
final class AbsoluteProgramPath {
  const AbsoluteProgramPath._(this.value);

  /// [raw] as a program file's path: absolute, with no empty, `.` or `..`
  /// segment and no trailing `/`, no NUL or whitespace, and only text JSON
  /// may carry. Null for anything else.
  static AbsoluteProgramPath? parse(String raw) =>
      _isCleanAbsolutePath(raw) ? AbsoluteProgramPath._(raw) : null;

  /// [json] as a path, or a [JsonFieldException] at its path when it is not
  /// a string or breaks [parse]'s rule.
  factory AbsoluteProgramPath.fromJson(JsonValue json) =>
      json.asParsed(parse, const WantedPhrase('an absolute program path'));

  final String value;

  /// Whether this is the file [program] names: its last segment is the name.
  bool isNamedFor(ProgramName program) => value.endsWith('/${program.value}');

  /// The path as a JSON string.
  String toJson() => value;

  @override
  bool operator ==(Object other) =>
      other is AbsoluteProgramPath && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}
