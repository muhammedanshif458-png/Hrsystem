// test/daily_update_feedback_test.dart
// Staff side of daily-update review: status chip, unread badge, replies,
// HR comment history, and filters.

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
  repo.currentUser.value = const Staff(
    id: 'employee_staff',
    authUserId: 'aabbccddeeff001122334455',
    name: 'Test Staff',
    email: 'test@example.com',
  );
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

class _FailedConversationRepository extends MockHRRepository {
  @override
  Future<List<DailyUpdateComment>> fetchDailyUpdateComments(String id) async {
    throw Exception('Conversation unavailable');
  }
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
    expect(find.byKey(const Key('reply_send')), findsNothing);
  });

  testWidgets('does not mark feedback seen when conversation fails to load',
      (tester) async {
    final repo = _FailedConversationRepository();
    repo.dailyUpdatesList.value = [
      DailyUpdate(
        id: 'u1',
        staffId: 'staff_test',
        title: 'Login page',
        updateText: 'Built the login screen',
        date: _today(),
        reviewStatus: 'REVIEWED',
        unreadFeedbackCount: 1,
      ),
    ];
    await tester.pumpWidget(_shell(repo));
    await tester.pump();
    await _openFeedbackFromHome(tester);

    expect(find.text('Conversation unavailable'), findsOneWidget);
    expect(repo.seenUpdateIds, isEmpty);
  });

  testWidgets('feedback conversation distinguishes comments and replies to HR',
      (tester) async {
    final repo = _repoWith(withHrComment: true);
    final feedbackAt = DateTime(2026, 12, 1, 9, 15);
    repo.mockComments['u1'] = [
      DailyUpdateComment(
        id: 'hr_c1',
        text: 'Good work, please add tests.',
        authorId: 'hr_1',
        authorName: 'Hana HR',
        authorRole: 'HR',
        createdAt: feedbackAt,
      ),
      DailyUpdateComment(
        id: 'staff_reply_1',
        parentId: 'hr_c1',
        text: 'Tests are added.',
        authorId: 'AABBCCDDEEFF001122334455',
        authorName: 'Test Staff',
        authorRole: 'STAFF',
        createdAt: feedbackAt.add(const Duration(minutes: 10)),
      ),
    ];
    await tester.pumpWidget(_shell(repo));
    await tester.pump();
    await _openFeedbackFromHome(tester);

    expect(find.text('Reviewed'), findsOneWidget);
    expect(find.text('Good work, please add tests.'), findsOneWidget);
    expect(find.text('Hana HR'), findsOneWidget);
    expect(find.text('Tests are added.'), findsOneWidget);
    expect(find.text('You'), findsOneWidget);
    expect(find.byKey(const Key('reply_to_hr_c1')), findsOneWidget);
    await tester.tap(find.byKey(const Key('reply_to_hr_c1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('reply_input')), findsOneWidget);
    expect(find.byKey(const Key('reply_send')), findsOneWidget);
    await tester.enterText(
        find.byKey(const Key('reply_input')), 'I added the requested tests.');
    await tester.tap(find.byKey(const Key('reply_send')));
    await tester.pumpAndSettle();
    expect(find.text('I added the requested tests.'), findsOneWidget);
    expect(repo.mockComments['u1']!.last.parentId, 'hr_c1');
    expect(repo.mockComments['u1']!.last.isFromHR, isFalse);
    expect(find.byKey(const Key('reply_menu_staff_reply_1')), findsOneWidget);
    expect(find.textContaining('Replying to'), findsNothing);
    expect(find.byKey(const Key('comment_hr_c1')), findsOneWidget);
    expect(find.byKey(const Key('comment_staff_reply_1')), findsOneWidget);
    expect(repo.mockComments['u1'], hasLength(3));
  });

  testWidgets('staff can delete own reply for everyone and sees tombstone',
      (tester) async {
    final repo = _repoWith(withHrComment: true);
    repo.mockComments['u1'] = [
      _hr('hr_c1', 'Please add tests.'),
      DailyUpdateComment(
        id: 'staff_reply_1',
        parentId: 'hr_c1',
        text: 'Tests are added.',
        authorId: 'AABBCCDDEEFF001122334455',
        authorName: 'Test Staff',
        authorRole: 'STAFF',
      ),
      DailyUpdateComment(
        id: 'other_reply',
        parentId: 'hr_c1',
        text: 'Different staff reply.',
        authorId: 'some_other_user',
        authorName: 'Other Staff',
        authorRole: 'STAFF',
      ),
    ];
    await tester.pumpWidget(_shell(repo));
    await tester.pump();
    await _openFeedbackFromHome(tester);

    expect(find.byKey(const Key('reply_menu_staff_reply_1')), findsOneWidget);
    expect(find.byKey(const Key('reply_menu_other_reply')), findsNothing);
    expect(find.byKey(const Key('reply_menu_hr_c1')), findsNothing);
    await tester.tap(find.byKey(const Key('reply_menu_staff_reply_1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete for Everyone'));
    await tester.pumpAndSettle();
    expect(find.text('Delete for Everyone?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm_delete_staff_reply_1')));
    await tester.pumpAndSettle();

    expect(find.text('This message was deleted'), findsOneWidget);
    expect(
        repo.mockComments['u1']!
            .singleWhere((c) => c.id == 'staff_reply_1')
            .isDeleted,
        isTrue);
    expect(find.byKey(const Key('reply_menu_staff_reply_1')), findsNothing);
  });

  test('repository refuses deleting HR and another users reply', () async {
    final repo = _repoWith(withHrComment: true);
    repo.mockComments['u1'] = [
      _hr('hr_c1', 'HR feedback'),
      DailyUpdateComment(
        id: 'other_reply',
        text: 'Reply from someone else',
        authorId: 'other_user',
        authorRole: 'STAFF',
      ),
    ];
    await expectLater(
        repo.deleteDailyUpdateReply('u1', 'hr_c1'), throwsException);
    await expectLater(
        repo.deleteDailyUpdateReply('u1', 'other_reply'), throwsException);
    expect(repo.mockComments['u1'], hasLength(2));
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
            of: find.byKey(const Key('summary_pending')),
            matching: find.text('1')),
        findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(const Key('summary_reviewed')),
            matching: find.text('1')),
        findsOneWidget);
    expect(find.text('New feedback'), findsNothing);
    expect(find.byKey(const Key('summary_unread')), findsNothing);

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
