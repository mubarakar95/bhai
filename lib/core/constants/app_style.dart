import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The two looks of the phone app.
enum AppStyle {
  /// Big words and big buttons.
  elderly('elderly'),

  /// Regular-size buttons and more on each screen.
  youth('youth');

  const AppStyle(this.code);

  final String code;

  static AppStyle? fromCode(String? code) {
    for (final style in values) {
      if (style.code == code) return style;
    }
    return null;
  }
}

AppStyle _current = AppStyle.elderly;

/// The look the app is drawn in. Changed only through [AppStyleNotifier].
AppStyle get currentStyle => _current;

@visibleForTesting
set currentStyle(AppStyle style) => _current = style;

bool get isYouthStyle => _current == AppStyle.youth;

/// Picks a size, or anything else, for the look the app is drawn in.
T styled<T>(T elderly, T youth) => isYouthStyle ? youth : elderly;

/// Outline of a button: a pill for elderly, gently rounded corners for youth.
OutlinedBorder buttonShape() => styled(
      const StadiumBorder(),
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    );

/// Text sizes on the screens are written for the elderly style; youth shows
/// them this much smaller. The text size chosen in Settings applies on top.
double get styleTextScale => styled(1, 0.9);

/// Loads the saved style. Call before the first frame, so the app never opens
/// in the wrong look.
Future<AppStyle?> loadSavedStyle() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final saved = AppStyle.fromCode(prefs.getString(AppStyleNotifier.prefKey));
    _current = saved ?? AppStyle.elderly;
    return saved;
  } catch (_) {
    return null;
  }
}

/// Holds the chosen style, or null while nobody has chosen one on this phone.
/// Until then the app uses the elderly style.
class AppStyleNotifier extends StateNotifier<AppStyle?> {
  AppStyleNotifier(super.saved);

  static const String prefKey = 'app_style';

  Future<void> setStyle(AppStyle style) async {
    _current = style;
    state = style;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefKey, style.code);
    } catch (_) {}
  }
}

/// Overridden in main() with the style saved on this phone.
final appStyleProvider = StateNotifierProvider<AppStyleNotifier, AppStyle?>((ref) {
  return AppStyleNotifier(null);
});
