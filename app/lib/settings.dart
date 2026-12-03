import 'controller.dart';
import 'storage.dart';

class Settings extends Controller {
  Settings({this.file, this._sensitive = false});

  static Future<Settings> load(JsonFile file) async {
    final json = await file.read();
    bool flag(String key) => json is Map && json[key] == true;
    return Settings(file: file, sensitive: flag('sensitive'));
  }

  final JsonFile? file;

  bool _sensitive;

  /// Whether the viewer asked to see content marked sensitive.
  bool get sensitive => _sensitive;
  set sensitive(bool value) => _set(() => _sensitive = value);

  void _set(void Function() change) {
    change();
    update();
    file?.write({'sensitive': _sensitive}).ignore();
  }
}
