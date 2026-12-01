// test/daily_update_feedback_test.dart
// Staff side of daily-update review: status chip, unread badge, HR comment
// thread, replies (only after HR commented), edit/delete own reply, filters.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hr_core/models.dart';
import 'package:hr_core/staff_screens.dart';
import 'mock_hr_repository.dart';

String _today() {
  final n = DateTime.now();
  return '${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
}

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

DailyUpdateComment _hr(String id, String text) => DailyUpdateComment(
      id: id,
      text: text,
      authorId: 'hr_1',
      authorName: 'Hana HR',
      authorRole: 'HR',
      createdAt: DateTime.now(),
    );

MockHRRepository _repoWith({bool withHrComment = false}) {
  final repo = MockHRRepository();
  repo.dailyUpdatesList.value = [
    DailyUpdate(
      id: 'u1',
      staffId: 'staff_test',
      title: 'Login page',
      updateText: 'Built the login screen',
      date: _today(),
      createdAt: DateTime.now(),
      reviewStatus: withHrComment ? 'REVIEWED' : 'PENDING',
      unreadFeedbackCount: withHrComment ? 1 : 0,
      commentCount: withHrComment ? 1 : 0,
      canReply: withHrComment,
    ),
  ];
  if (withHrComment) {
    repo.mockComments['u1'] = [_hr('hr_c1', 'Good work, please add tests.')];
  }
  return repo;
}

Future<void> _openFeedbackFromHome(WidgetTester tester) async {
  final btn = find.byKey(const Key('view_update_feedback'));
  await tester.ensureVisible(btn);
  await tester.tap(btn);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('home card shows Pending review and no badge without feedback',
      (tester) async {
    await tester.pumpWidget(_shell(_repoWith()));
    await tester.pump();
    expect(find.text('Pending review'), findsOneWidget);
    expect(find.byKey(const Key('unread_feedback_badge')), findsNothing);
    expect(find.text('View HR feedback'), findsOneWidget);
  });

  testWidgets('home card shows Reviewed + unread badge; opening clears it',
      (tester) async {
    final repo = _repoWith(withHrComment: true);
    await tester.pumpWidget(_shell(repo));
    await tester.pump();
    expect(find.text('Reviewed'), findsOneWidget);
    expect(find.text('1 new HR comment'), findsOneWidget);

    await _openFeedbackFromHome(tester);
    expect(find.text('Good work, please add tests.'), findsOneWidget);
    expect(find.text('Hana HR'), findsOneWidget);
    expect(repo.seenUpdateIds, contains('u1'));

    await tester.pageBack();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('1 new HR comment'), findsNothing);
  });

  testWidgets('no reply box until HR has commented', (tester) async {
    await tester.pumpWidget(_shell(_repoWith()));
    await tester.pump();
    await _openFeedbackFromHome(tester);
    expect(find.textContaining('No feedback from HR yet'), findsOneWidget);
    expect(find.byKey(const Key('reply_input')), findsNothing);
  });

  testWidgets('reply to HR, then edit and delete own reply', (tester) async {
    final repo = _repoWith(withHrComment: true);
    await tester.pumpWidget(_shell(repo));
    await tester.pump();
    await _openFeedbackFromHome(tester);

    // Reply (attached to the HR comment)
    await tester.enterText(
        find.byKey(const Key('reply_input')), 'Okay, will do');
    await tester.tap(find.byKey(const Key('reply_send')));
    await tester.pumpAndSettle();
    expect(find.text('Okay, will do'), findsOneWidget);
    expect(find.text('You'), findsOneWidget);
    final reply = repo.mockComments['u1']!.last;
    expect(reply.parentId, 'hr_c1');

    // Edit
    await tester.tap(find.byKey(Key('reply_menu_${reply.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit').last);
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const Key('edit_reply_input')), 'Okay, tests added');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Okay, tests added'), findsOneWidget);
    expect(find.textContaining('edited'), findsOneWidget);

    // Delete
    await tester.tap(find.byKey(Key('reply_menu_${reply.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Okay, tests added'), findsNothing);
    expect(find.text('Good work, please add tests.'), findsOneWidget);
  });

  testWidgets('All updates page: counters and Pending/Reviewed filter',
      (tester) async {
    final repo = _repoWith(withHrComment: true);
    repo.dailyUpdatesList.value = [
      ...repo.dailyUpdatesList.value,
      const DailyUpdate(
          id: 'u2',
          staffId: 'staff_test',
          title: 'Attendance page',
          updateText: 'Built attendance',
          date: '2026-11-30'),
    ];
    await tester.pumpWidget(_shell(repo));
    await tester.pump();

    final all = find.byKey(const Key('open_all_updates'));
    await tester.ensureVisible(all);
    await tester.tap(all);
    await tester.pumpAndSettle();

    expect(find.text('My Work Updates'), findsOneWidget);
    expect(find.text('Login page'), findsOneWidget);
    expect(find.text('Attendance page'), findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(const Key('summary_total')),
            matching: find.text('2')),
        findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(const Key('summary_unread')),
            matching: find.text('1')),
        findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Reviewed'));
    await tester.pumpAndSettle();
    expect(find.text('Login page'), findsOneWidget);
    expect(find.text('Attendance page'), findsNothing);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Pending'));
    await tester.pumpAndSettle();
    expect(find.text('Login page'), findsNothing);
    expect(find.text('Attendance page'), findsOneWidget);
  });
}
