import 'package:shared_preferences/shared_preferences.dart';

/// Local-only progress. Nothing leaves the device.
class Progress {
  static late SharedPreferences _p;

  static Future<void> init() async {
    _p = await SharedPreferences.getInstance();
  }

  /// Test builds only: `--dart-define=UNLOCK_ALL=true` opens every level.
  static const bool _unlockAll = bool.fromEnvironment('UNLOCK_ALL');

  /// Highest level the player may open.
  static int get unlocked => _unlockAll ? 500 : (_p.getInt('unlocked') ?? 1);

  static int stars(int level) => _p.getInt('stars_$level') ?? 0;

  static Future<void> complete(int level, int stars) async {
    if (stars > Progress.stars(level)) await _p.setInt('stars_$level', stars);
    if (level + 1 > unlocked) await _p.setInt('unlocked', level + 1);
  }
}
