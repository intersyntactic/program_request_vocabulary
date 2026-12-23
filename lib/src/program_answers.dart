import 'package:checked_json/checked_json.dart';

/// The release the program that answered says it is: its package's name
/// and version, such as `is_docx_reader` `0.3.0`. The program prints it, so
/// it is the program's claim; the programs folder, not this, fixes which
/// build ran.
final class ProgramRelease {
  const ProgramRelease._(this.name, this.version);

  /// [name] and [version] as a release, or null unless [name] is a Dart
  /// package name (lower-case letters, digits and `_`, starting with a
  /// letter, at most 64) and [version] is a semantic version of at most 64
  /// characters, such as `0.3.0` or `1.0.0-dev.2+build.5`.
  static ProgramRelease? parse(String name, String version) =>
      _packageName.hasMatch(name) &&
          version.length <= 64 &&
          _semanticVersion.hasMatch(version)
      ? ProgramRelease._(name, version)
      : null;

  final String name;
  final String version;

  JsonObject toJson() => .of({'name': name, 'version': version});

  /// [json] as a release; a key it doesn't read, or a name or version
  /// [parse] refuses, is a [JsonFieldException] at its path.
  factory ProgramRelease.fromJson(JsonValue json) => json.asObject().strictly(
    (r) =>
        parse(r.string('name'), r.string('version')) ??
        (throw JsonFieldException.at(
          json.path,
          const WantedPhrase('a package name and a semantic version'),
        )),
  );

  @override
  bool operator ==(Object other) =>
      other is ProgramRelease && other.name == name && other.version == version;

  @override
  int get hashCode => Object.hash(name, version);

  @override
  String toString() => '$name $version';
}

final _packageName = RegExp(r'^[a-z][a-z0-9_]{0,63}$');
final _semanticVersion = RegExp(
  r'^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)'
  r'(-[0-9A-Za-z-]+(\.[0-9A-Za-z-]+)*)?(\+[0-9A-Za-z-]+(\.[0-9A-Za-z-]+)*)?$',
);

/// A window of a longer text: [text] is the code points from [start] up to
/// [end] of a text [total] code points long.
///
/// Every count is in Unicode code points (`String.runes`), never UTF-16
/// code units, so a program and a reader of its answer count the same
/// thing. The next window starts at [end]; it is the last when [end] is
/// [total].
final class TextWindow {
  const TextWindow._(this.text, this.start, this.end, this.total);

  /// The window, or null unless `0 <= start <= end <= total`, [text] is
  /// exactly `end - start` code points long, it is empty only when it is
  /// the last (so reading on from [end] always moves), and JSON may carry
  /// [text] (see [isInterchangeText]).
  static TextWindow? parse({
    required String text,
    required int start,
    required int end,
    required int total,
  }) =>
      0 <= start &&
          start <= end &&
          end <= total &&
          (start < end || end == total) &&
          text.runes.length == end - start &&
          isInterchangeText(text)
      ? TextWindow._(text, start, end, total)
      : null;

  final String text;
  final int start;
  final int end;
  final int total;

  /// Whether this window reaches the end of the text.
  bool get isLast => end == total;

  JsonObject toJson() =>
      .of({'text': text, 'start': start, 'end': end, 'total': total});

  /// [json] as a window; a key it doesn't read, or counts [parse] refuses,
  /// is a [JsonFieldException] at its path.
  factory TextWindow.fromJson(JsonValue json) => json.asObject().strictly(
    (r) =>
        parse(
          text: r.string('text'),
          start: r.integer('start'),
          end: r.integer('end'),
          total: r.integer('total'),
        ) ??
        (throw JsonFieldException.at(
          json.path,
          const WantedPhrase('a window whose counts agree with its text'),
        )),
  );
}

/// Why a program refused its work, from the closed set that program
/// documents, such as `notWordDocument`. This type checks only the shape:
/// a lower-case letter, then letters and digits, at most 64 in all. Which
/// identifiers a program may say is its own.
final class RefusalIdentifier {
  const RefusalIdentifier._(this.value);

  /// [raw] as an identifier, or null unless it has the shape.
  static RefusalIdentifier? parse(String raw) =>
      _identifier.hasMatch(raw) ? RefusalIdentifier._(raw) : null;

  final String value;

  String toJson() => value;

  @override
  bool operator ==(Object other) =>
      other is RefusalIdentifier && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

final _identifier = RegExp(r'^[a-z][a-zA-Z0-9]{0,63}$');

/// [output] as the one JSON object a program printed on one line, with at
/// most one `\n` after it, or null when it is anything else.
JsonValue? oneLineOfJson(String output) {
  final line = output.endsWith('\n')
      ? output.substring(0, output.length - 1)
      : output;
  if (line.contains('\n')) return null;
  try {
    return JsonValue.decode(line);
  } on FormatException {
    return null;
  }
}
