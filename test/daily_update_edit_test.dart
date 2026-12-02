// test/daily_update_edit_test.dart
// "Edit Update" must edit today's update in place (no duplicate records),
// an older update must lead to "Add Update", and the submitted time must come
// from createdAt instead of the date-only field.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hr_core/models.dart';
import 'package:hr_core/staff_screens.dart';
import 'mock_hr_repository.dart';

class _TrackingRepo extends MockHRRepository {
  int submitCalls = 0;
  int updateCalls = 0;
  String? updatedId;

  @override
  Future<DailyUpdate> submitDailyUpdate(String title, String text) {
    submitCalls++;
    return super.submitDailyUpdate(title, text);
  }

  @override
  Future<DailyUpdate> updateDailyUpdate(String id, String title, String text) {
    updateCalls++;
    updatedId = id;
    return super.updateDailyUpdate(id, title, text);
  }
}

String _day(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

Widget _shell(MockHRRepository repo) => MaterialApp(
      home: StaffHubShell(
        repository: repo,
        pageIndex: 0,
        department: 'Tech',
        staff: const Staff(
          id: 'staff_test',
          name: 'Test Staff',
          email: 'test@example.com',
          department: 'Tech',
          role: Role.staff,
          status: Status.active,
        ),
        workMode: 'Office',
        workLocation: null,
        onNavigate: (_) {},
        onLogout: () {},
      ),
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets("editing today's update updates it in place (no duplicate)",
      (tester) async {
    final repo = _TrackingRepo();
    repo.dailyUpdatesList.value = [
      DailyUpdate(
        id: 'today_1',
        staffId: 'staff_test',
        title: 'Morning',
        updateText: 'First version',
        date: _day(DateTime.now()),
        createdAt: DateTime.now(),
      ),
    ];

    await tester.pumpWidget(_shell(repo));
    await tester.pump();
    expect(find.text('Edit Update  ›'), findsOneWidget);

    await tester.ensureVisible(find.text('Edit Update  ›'));
    await tester.tap(find.text('Edit Update  ›'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Enter update title'), findsOneWidget);
    expect(find.text('First version'), findsOneWidget); // pre-filled

    await tester.enterText(
        find.widgetWithText(TextField, "Enter today's work update"),
        'Second version');
    await tester.tap(find.text('Save Update'));
    await tester.pumpAndSettle();

    expect(repo.updateCalls, 1);
    expect(repo.updatedId, 'today_1');
    expect(repo.submitCalls, 0);
    expect(repo.dailyUpdatesList.value, hasLength(1));
    expect(repo.dailyUpdatesList.value.single.updateText, 'Second version');
    expect(find.text('Second version'), findsOneWidget);
  });

  testWidgets('an update from a previous day leads to Add Update (new record)',
      (tester) async {
    final repo = _TrackingRepo();
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    repo.dailyUpdatesList.value = [
      DailyUpdate(
        id: 'old_1',
        staffId: 'staff_test',
        title: 'Yesterday',
        updateText: 'Old work',
        date: _day(yesterday),
        createdAt: yesterday,
      ),
    ];

    await tester.pumpWidget(_shell(repo));
    await tester.pump();
    expect(find.text('Add Update  ›'), findsOneWidget);

    await tester.ensureVisible(find.text('Add Update  ›'));
    await tester.tap(find.text('Add Update  ›'));
    await tester.pumpAndSettle();
    expect(find.text('Old work'), findsNothing); // starts empty

    await tester.enterText(
        find.widgetWithText(TextField, 'Enter update title'), 'Today');
    await tester.enterText(
        find.widgetWithText(TextField, "Enter today's work update"), 'New work');
    await tester.tap(find.text('Save Update'));
    await tester.pumpAndSettle();

    expect(repo.submitCalls, 1);
    expect(repo.updateCalls, 0);
    expect(repo.dailyUpdatesList.value, hasLength(2));
  });

  test('fromJson takes the time from createdAt and the day from date', () {
    final u = DailyUpdate.fromJson({
      '_id': 'x',
      'title': 'T',
      'updateText': 'D',
      'date': '2026-12-01',
      'createdAt': '2026-12-01T09:45:00.000Z',
    });
    final expected = DateTime.parse('2026-12-01T09:45:00.000Z').toLocal();
    expect(u.date, '2026-12-01');
    expect(u.createdAt, expected);
    expect(u.createdAt!.hour == 0 && u.createdAt!.minute == 0, isFalse);
  });

  test('fromJson does not invent submission time from the work date', () {
    final update = DailyUpdate.fromJson({
      '_id': 'u-no-created-at',
      'date': '2026-12-01',
      'title': 'Update',
      'updateText': 'Details',
    });
    expect(update.createdAt, isNull);
    expect(update.date, '2026-12-01');
  });
}
