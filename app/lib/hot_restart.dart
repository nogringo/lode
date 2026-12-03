// ignore_for_file: implementation_imports
import 'dart:ffi';

import 'package:media_kit/ffi/ffi.dart';
import 'package:media_kit/generated/libmpv/bindings.dart';
import 'package:media_kit/src/player/native/core/native_library.dart';
import 'package:media_kit/src/player/native/utils/android_helper.dart';
import 'package:media_kit/src/player/native/utils/native_reference_holder.dart';

/// Quits the players a hot restart left behind, in place of media_kit.
///
/// media_kit 1.2.6 quits them with their wakeup callback still pointing into
/// the isolate the restart killed, and mpv crashes calling it. Must run before
/// `MediaKit.ensureInitialized`, whose own cleanup then never runs.
///
/// Fixed on media_kit's main but unreleased: remove once a version after 1.2.6
/// ships (https://github.com/media-kit/media-kit/issues/1397).
void quitPlayersLeftByHotRestart() {
  // The holder's file lives in the directory AndroidHelper finds.
  AndroidHelper.ensureInitialized();
  NativeReferenceHolder.ensureInitialized((players) {
    final mpv = MPV(DynamicLibrary.open(NativeLibrary.path));
    final quit = 'quit'.toNativeUtf8();
    for (final player in players) {
      mpv.mpv_set_wakeup_callback(player.cast(), nullptr, nullptr);
      mpv.mpv_command_string(player.cast(), quit.cast());
    }
    calloc.free(quit);
  });
}
