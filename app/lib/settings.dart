import 'controller.dart';
import 'storage.dart';

class Settings extends Controller {
  Settings({
    this.file,
    this._sensitive = false,
    this._backupOffered = false,
    this._backedUp = false,
    this._muted = false,
  });

  static Future<Settings> load(JsonFile file) async {
    final json = await file.read();
    bool flag(String key) => json is Map && json[key] == true;
    return Settings(
      file: file,
      sensitive: flag('sensitive'),
      backupOffered: flag('backupOffered'),
      backedUp: flag('backedUp'),
      muted: flag('muted'),
    );
  }

  final JsonFile? file;

  bool _sensitive;
  bool _backupOffered;
  bool _backedUp;
  bool _muted;

  /// Whether the viewer asked to see content marked sensitive.
  bool get sensitive => _sensitive;
  set sensitive(bool value) => _set(() => _sensitive = value);

  /// Whether the app already suggested backing up the key.
  bool get backupOffered => _backupOffered;
  set backupOffered(bool value) => _set(() => _backupOffered = value);

  /// Whether the viewer has a copy of the key outside the app.
  bool get backedUp => _backedUp;
  set backedUp(bool value) => _set(() => _backedUp = value);

  /// Whether videos play without sound.
  bool get muted => _muted;
  set muted(bool value) => _set(() => _muted = value);

  void _set(void Function() change) {
    change();
    update();
    file?.write({
      'sensitive': _sensitive,
      'backupOffered': _backupOffered,
      'backedUp': _backedUp,
      'muted': _muted,
    }).ignore();
  }
}
