import 'package:dostr_nip01/dostr_nip01.dart';

/// Publishes [event], also to the read relays of [recipient] when given: true
/// once a relay accepts it.
typedef SendEvent = Future<bool> Function(
  Nip01Event event, {
  String? recipient,
});
