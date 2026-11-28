/// A started program printed [text] on [channel]: what a [RunsPrograms]
/// driver reports while the program runs, before its outcome.
final class Printed {
  const Printed(this.channel, this.text);

  final Channel channel;
  final String text;
}

enum Channel { stdout, stderr }
