import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/app_language.dart';

/// Shows a date of birth the way Aadhaar cards print it, in every language.
String formatDateOfBirth(DateTime date) =>
    '${'${date.day}'.padLeft(2, '0')}/${'${date.month}'.padLeft(2, '0')}/${'${date.year}'.padLeft(4, '0')}';

/// Reads dd/mm/yyyy. Null when it is not finished or not a real date.
DateTime? parseDateOfBirth(String text) {
  final match = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$').firstMatch(text);
  if (match == null) return null;
  final day = int.parse(match[1]!), month = int.parse(match[2]!), year = int.parse(match[3]!);
  final date = DateTime(year, month, day);
  // DateTime turns 31/02 into 3 March instead of refusing it.
  return date.day == day && date.month == month && date.year == year ? date : null;
}

/// Date of birth typed as dd/mm/yyyy, with a calendar for those who prefer it.
/// The slashes appear by themselves.
class DateOfBirthField extends StatefulWidget {
  const DateOfBirthField({super.key, required this.value, required this.onChanged});

  final DateTime? value;

  /// Gets null while the typed date is unfinished or can't be a guest's.
  final ValueChanged<DateTime?> onChanged;

  @override
  State<DateOfBirthField> createState() => _DateOfBirthFieldState();
}

class _DateOfBirthFieldState extends State<DateOfBirthField> {
  late final _text = TextEditingController(
      text: widget.value == null ? '' : formatDateOfBirth(widget.value!));

  static final DateTime _first = DateTime(1920);

  /// Guests are at least 14 years old.
  static DateTime get _last {
    final now = DateTime.now();
    return DateTime(now.year - 14, now.month, now.day);
  }

  DateTime? _accepted(String text) {
    final date = parseDateOfBirth(text);
    return date == null || date.isBefore(_first) || date.isAfter(_last) ? null : date;
  }

  @override
  void didUpdateWidget(DateOfBirthField old) {
    super.didUpdateWidget(old);
    // The form was filled from a saved guest, or cleared.
    if (widget.value == old.value || widget.value == _accepted(_text.text)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final value = widget.value;
      if (value != _accepted(_text.text)) {
        _text.text = value == null ? '' : formatDateOfBirth(value);
      }
    });
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _openCalendar() async {
    final start = _accepted(_text.text) ?? DateTime(1995);
    final picked = await showDatePicker(
      context: context,
      initialDate: start,
      firstDate: _first,
      lastDate: _last,
      initialEntryMode: DatePickerEntryMode.calendarOnly,
      initialDatePickerMode: DatePickerMode.year,
    );
    if (picked == null || !mounted) return;
    _text.text = formatDateOfBirth(picked);
    widget.onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: _text,
      keyboardType: TextInputType.number,
      inputFormatters: [_SlashFormatter()],
      autovalidateMode: AutovalidateMode.onUnfocus,
      decoration: InputDecoration(
        labelText: tr('Date of Birth *'),
        hintText: 'dd/mm/yyyy',
        prefixIcon: const Icon(Icons.cake_rounded),
        suffixIcon: IconButton(
          icon: const Icon(Icons.calendar_today_rounded),
          tooltip: tr('Open calendar'),
          onPressed: _openCalendar,
        ),
      ),
      onChanged: (text) => widget.onChanged(_accepted(text)),
      validator: (text) {
        if (text == null || text.isEmpty) return tr('Please select Date of Birth.');
        final date = parseDateOfBirth(text);
        // A guest saved earlier keeps their date, whatever it is.
        if (date != null && date == widget.value) return null;
        if (date == null) return tr('Write the date as {0}', ['dd/mm/yyyy']);
        if (date.isAfter(_last)) return tr('The guest must be at least 14 years old');
        return _accepted(text) == null ? tr('Please check the year') : null;
      },
    );
  }
}

/// Keeps digits only and puts the slashes of dd/mm/yyyy between them.
class _SlashFormatter extends TextInputFormatter {
  static final _notDigit = RegExp(r'\D');

  @override
  TextEditingValue formatEditUpdate(TextEditingValue before, TextEditingValue after) {
    // "5/8/1995" and "5-8-1995" typed or pasted with separators get their zeros.
    var typed = after.text;
    if (typed.length > before.text.length) {
      typed = typed.replaceAllMapped(RegExp(r'(?<!\d)(\d)(?=\D)'), (m) => '0${m[1]}');
    }
    var digits = typed.replaceAll(_notDigit, '');
    if (digits.length > 8) digits = digits.substring(0, 8);

    final text = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i == 2 || i == 4) text.write('/');
      text.write(digits[i]);
    }

    // Keep the cursor behind the same digit, so a mistake in the middle can be fixed.
    final cursor = after.selection.end < 0 ? after.text.length : after.selection.end;
    final digitsAfterCursor = after.text.substring(cursor).replaceAll(_notDigit, '').length;
    var offset = text.length;
    for (var left = digitsAfterCursor; left > 0 && offset > 0; offset--) {
      if (text.toString()[offset - 1] != '/') left--;
    }
    // Before a slash, not after it, so deleting backwards never gets stuck on one.
    if (offset > 0 && offset < text.length && text.toString()[offset - 1] == '/') offset--;
    return TextEditingValue(
      text: text.toString(),
      selection: TextSelection.collapsed(offset: offset),
    );
  }
}
