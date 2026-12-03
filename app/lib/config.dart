import 'package:flutter/foundation.dart';

// An Android emulator reaches the Mac at 10.0.2.2, the iOS simulator at localhost.
String get lodeServer => const bool.hasEnvironment('LODE_SERVER')
    ? const String.fromEnvironment('LODE_SERVER')
    : defaultTargetPlatform == TargetPlatform.android
    ? 'http://10.0.2.2:8000'
    : 'http://localhost:8000';

const feedPageSize = 10;

// How close to the end of the loaded notes the next page is asked for.
const feedPrefetchDistance = 3;
