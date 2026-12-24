import 'package:checked_json/checked_json.dart';

/// What a file is, as a media type such as
/// `application/vnd.openxmlformats-officedocument.wordprocessingml.document`:
/// a `type/subtype` with optional `; name=value` parameters, in the same
/// grammar as is_web_request_vocabulary's `ContentType`, so a built file's
/// type can be sent as its `content-type` unchanged and compared with one
/// by value.
///
/// [value] is exactly the text parsed: nothing is lowercased, trimmed or
/// reordered. So two equal types are byte-for-byte the same header, and the
/// header sent is the one the flight rule's row signed off.
final class MediaType {
  const MediaType._(this.value);

  /// [raw] as a media type, or null unless it is `type/subtype` made of
  /// HTTP tokens, each parameter a token `=` a token or a quoted string,
  /// with no leading or trailing whitespace.
  static MediaType? parse(String raw) =>
      _mediaType.hasMatch(raw) ? MediaType._(raw) : null;

  static const _token = r"[!#$%&'*+\-.^_`|~0-9A-Za-z]+";
  static const _quoted = r'"(?:[\t \x21\x23-\x5b\x5d-\x7e]|\\[\t\x20-\x7e])*"';
  static final _mediaType = RegExp(
    '^$_token/$_token(?:[ \t]*;[ \t]*$_token=(?:$_token|$_quoted))*\$',
  );

  final String value;

  /// The media type as a JSON string.
  String toJson() => value;

  /// [json] as a media type, or a [JsonFieldException] at its path when it
  /// is not a string or [parse] refuses it.
  factory MediaType.fromJson(JsonValue json) =>
      json.asParsed(parse, const WantedPhrase('a media type'));

  @override
  bool operator ==(Object other) => other is MediaType && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}
