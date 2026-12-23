import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:room_rental/core/services/supabase_service.dart';
import 'package:room_rental/features/settings/presentation/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Settings shows refused changes, fits large text, and removes them only on confirm',
      (tester) async {
    tester.view.physicalSize = const Size(360, 3600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = SupabaseService.instance;
    await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      await db.initialize();
      await db.signIn('owner1@test.com', 'x').catchError((_) => false);
    });
    db.rejectedSyncItems.addAll([
      {'table': 'payments', 'action': 'insert', 'id': null, 'data': <String, dynamic>{}},
      {'table': 'payments', 'action': 'insert', 'id': null, 'data': <String, dynamic>{}},
      {'table': 'rooms', 'action': 'insert', 'id': null, 'data': <String, dynamic>{}},
    ]);

    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.4)),
          child: child!,
        ),
        home: const SettingsScreen(),
      ),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump(const Duration(seconds: 1));

    expect(find.textContaining('2 payments, 1 room'), findsOneWidget);

    await tester.ensureVisible(find.text('REMOVE'));
    await tester.tap(find.text('REMOVE'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('GO BACK'));
    await tester.pumpAndSettle();
    expect(db.rejectedSyncItems, hasLength(3));

    await tester.tap(find.text('REMOVE'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('REMOVE').last);
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();
    expect(db.rejectedSyncItems, isEmpty);
    expect(find.textContaining('not saved to the cloud'), findsNothing);
  });
}
