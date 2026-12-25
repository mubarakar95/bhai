import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:room_rental/core/l10n/app_language.dart';
import 'package:room_rental/core/widgets/date_of_birth_field.dart';

void main() {
  test('dates are written and read as dd/mm/yyyy', () {
    expect(formatDateOfBirth(DateTime(1958, 3, 7)), '07/03/1958');
    expect(parseDateOfBirth('07/03/1958'), DateTime(1958, 3, 7));
    expect(parseDateOfBirth('31/02/1958'), isNull);
    expect(parseDateOfBirth('07/13/1958'), isNull);
    expect(parseDateOfBirth('07/03/19'), isNull);
  });

  test('calendars in English take the day before the month', () {
    expect(AppLanguage.english.locale, const Locale('en', 'IN'));
  });

  late DateTime? value;
  late StateSetter rebuild;
  final form = GlobalKey<FormState>();

  Future<void> show(WidgetTester tester, DateTime? start) async {
    value = start;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Form(
          key: form,
          child: StatefulBuilder(builder: (context, setState) {
            rebuild = setState;
            return DateOfBirthField(value: value, onChanged: (d) => setState(() => value = d));
          }),
        ),
      ),
    ));
  }

  String text(WidgetTester tester) =>
      tester.widget<EditableText>(find.byType(EditableText)).controller.text;

  testWidgets('slashes appear while typing only numbers', (tester) async {
    await show(tester, null);
    expect(form.currentState!.validate(), isFalse);
    await tester.enterText(find.byType(TextFormField), '15081995');
    expect(text(tester), '15/08/1995');
    expect(value, DateTime(1995, 8, 15));
    expect(form.currentState!.validate(), isTrue);

    await tester.enterText(find.byType(TextFormField), '');
    expect(value, isNull);
    await tester.enterText(find.byType(TextFormField), '5/8/1995');
    expect(value, DateTime(1995, 8, 5));
  });

  testWidgets('deleting backwards goes past the slash', (tester) async {
    await show(tester, DateTime(1995, 8, 15));
    await tester.showKeyboard(find.byType(TextFormField));
    // Backspace right after the first slash.
    tester.testTextInput.updateEditingValue(const TextEditingValue(
        text: '1508/1995', selection: TextSelection.collapsed(offset: 2)));
    await tester.pump();
    expect(text(tester), '15/08/1995');
    expect(tester.widget<EditableText>(find.byType(EditableText)).controller.selection.baseOffset, 2);
  });

  testWidgets('dates that can not be right are refused', (tester) async {
    await show(tester, null);
    for (final wrong in ['31021995', '01011900', '0101${DateTime.now().year}', '1508']) {
      await tester.enterText(find.byType(TextFormField), wrong);
      expect(value, isNull, reason: wrong);
      expect(form.currentState!.validate(), isFalse, reason: wrong);
    }
  });

  testWidgets('a saved guest fills the field, and clearing the guest empties it', (tester) async {
    await show(tester, null);
    rebuild(() => value = DateTime(1960, 1, 2));
    await tester.pumpAndSettle();
    expect(text(tester), '02/01/1960');
    rebuild(() => value = null);
    await tester.pumpAndSettle();
    expect(text(tester), '');
  });
}
