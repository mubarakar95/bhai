import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/iphone_app.dart';
import 'translations_hi.dart';
import 'translations_ml.dart';
import 'translations_ta.dart';
import 'whatsapp_payment_texts.dart';

/// The languages the app can be shown in.
enum AppLanguage {
  malayalam('ml', 'മലയാളം', 'Malayalam', 'അ'),
  hindi('hi', 'हिन्दी', 'Hindi', 'अ'),
  tamil('ta', 'தமிழ்', 'Tamil', 'அ'),
  english('en', 'English', 'English', 'A');

  const AppLanguage(this.code, this.nativeName, this.englishName, this.letter);

  final String code;
  final String nativeName;
  final String englishName;

  /// First letter of the alphabet, shown as a picture for people who
  /// recognise their script faster than the name.
  final String letter;

  /// English is Indian English, so calendars take dd/mm/yyyy, not mm/dd/yyyy.
  Locale get locale => this == english ? const Locale('en', 'IN') : Locale(code);

  static AppLanguage? fromCode(String? code) {
    for (final language in values) {
      if (language.code == code) return language;
    }
    return null;
  }
}

const Map<AppLanguage, Map<String, String>> translations = {
  AppLanguage.malayalam: translationsMl,
  AppLanguage.hindi: translationsHi,
  AppLanguage.tamil: translationsTa,
};

AppLanguage _current = AppLanguage.english;

/// The language [tr] and [trDate] use. Changed only through [AppLanguageNotifier].
AppLanguage get currentLanguage => _current;

@visibleForTesting
set currentLanguage(AppLanguage language) => _current = language;

/// Shows [english] in the chosen language. The English text is the lookup key,
/// so text without a translation still appears, in English.
///
/// Put changing parts in as {0}, {1}...: `tr('{0} guests', [count])`.
/// Never save the result or compare against it: saved data stays in English.
String tr(String english, [List<Object?> args = const []]) =>
    trIn(_current, english, args);

/// [tr] for a given language, for screens that preview a language.
String trIn(AppLanguage language, String english, [List<Object?> args = const []]) {
  var text = translations[language]?[english];
  if (!isIPhoneApp) text ??= whatsAppPaymentTexts[language]?[english];
  text ??= english;
  if (args.isEmpty) return text;
  return text.replaceAllMapped(RegExp(r'\{(\d+)\}'), (match) {
    final index = int.parse(match[1]!);
    return index < args.length ? '${args[index]}' : match[0]!;
  });
}

/// Words for the codes saved in the database, such as `bank_transfer`.
const Map<String, String> _codeLabels = {
  'PG': 'PG',
  'hostel': 'Hostel',
  'guest_house': 'Guest house',
  'camp': 'Camp',
  'hourly': 'Hourly',
  'daily': 'Daily',
  'monthly': 'Monthly',
  'active': 'Staying now',
  'checked_out': 'Checked out',
  'checkout': 'Checked out',
  'blacklisted': 'Blacklisted',
  'deposit': 'Deposit',
  'advance': 'Advance',
  'rent': 'Rent',
  'refund': 'Refund',
  'upi': 'UPI',
  'cash': 'Cash',
  'bank_transfer': 'Bank transfer',
  'card': 'Card',
  'blacklist': 'Blacklist',
  'police_complaint': 'Police complaint',
  'flag_for_review': 'Flag for review',
};

/// Shows a code from the database in words, in the chosen language.
String trCode(String code) => tr(_codeLabels[code] ?? code.replaceAll('_', ' '));

/// Formats [date] with month names in the chosen language.
String trDate(String pattern, DateTime date) {
  // English is built in; the other languages need [loadSavedLanguage] first.
  final locale = _current == AppLanguage.english ? null : _current.code;
  return DateFormat(pattern, locale).format(date);
}

/// Loads month names and the saved language. Call before the first frame, so
/// the app never opens in the wrong language.
Future<AppLanguage?> loadSavedLanguage() async {
  await initializeDateFormatting();
  try {
    final prefs = await SharedPreferences.getInstance();
    final saved = AppLanguage.fromCode(prefs.getString(AppLanguageNotifier.prefKey));
    _current = saved ?? AppLanguage.english;
    return saved;
  } catch (_) {
    return null;
  }
}

/// Holds the chosen language, or null while nobody has chosen one on this phone.
class AppLanguageNotifier extends StateNotifier<AppLanguage?> {
  AppLanguageNotifier(super.saved);

  static const String prefKey = 'app_language';

  Future<void> setLanguage(AppLanguage language) async {
    _current = language;
    state = language;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefKey, language.code);
    } catch (_) {}
  }
}

/// Overridden in main() with the language saved on this phone.
final appLanguageProvider = StateNotifierProvider<AppLanguageNotifier, AppLanguage?>((ref) {
  return AppLanguageNotifier(null);
});
