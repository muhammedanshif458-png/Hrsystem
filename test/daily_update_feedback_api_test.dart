import 'package:flutter_test/flutter_test.dart';
import 'package:hr_core/config/api_config.dart';
import 'package:hr_core/hr_repository.dart';
import 'package:hr_core/services/api_service.dart';

class _FeedbackApi extends ApiService {
  final gets = <String>[];
  final posts = <(String, Map<String, dynamic>?)>[];
  final responses = <String, dynamic>{};

  @override
  Future<dynamic> get(String endpoint,
      {Map<String, dynamic>? queryParams}) async {
    gets.add(endpoint);
    return responses[endpoint] ?? {'success': true, 'data': []};
  }

  @override
  Future<dynamic> post(String endpoint,
      {Map<String, dynamic>? body, bool requiresAuth = true}) async {
    posts.add((endpoint, body));
    return responses[endpoint] ??
        {'success': true, 'data': <String, dynamic>{}};
  }
}

void main() {
  late _FeedbackApi api;
  late HRRepositoryImpl repository;

  setUp(() {
    api = _FeedbackApi();
    repository = HRRepositoryImpl(api: api);
  });

  tearDown(() => repository.dispose());

  test('loads own update metadata from staff daily-updates endpoint', () async {
    api.responses[ApiConfig.dailyUpdates] = {
      'success': true,
      'data': [
        {
          '_id': 'u1',
          'employee': 'staff-1',
          'title': 'Shift report',
          'updateText': 'Closed the deployment.',
          'reviewStatus': 'REVIEWED',
          'commentCount': 2,
          'unreadFeedbackCount': 1,
          'createdAt': '2026-10-23T10:00:00.000Z',
        },
      ],
    };

    final updates = await repository.fetchMyDailyUpdates();

    expect(api.gets, contains(ApiConfig.dailyUpdates));
    expect(updates.single.reviewStatus, 'REVIEWED');
    expect(updates.single.commentCount, 2);
    expect(updates.single.unreadFeedbackCount, 1);
  });

  test('loads one update and chronological HR conversation records', () async {
    api.responses[ApiConfig.dailyUpdateById('u1')] = {
      'success': true,
      'data': {
        '_id': 'u1',
        'title': 'Shift report',
        'reviewStatus': 'REVIEWED'
      },
    };
    api.responses[ApiConfig.dailyUpdateComments('u1')] = {
      'success': true,
      'data': [
        {
          '_id': 'hr1',
          'text': 'Please include the result.',
          'authorName': 'Hana HR',
          'authorRole': 'HR',
          'createdAt': '2026-10-23T11:00:00.000Z',
        },
        {
          '_id': 'staff1',
          'parentId': 'hr1',
          'text': 'Added.',
          'authorRole': 'STAFF',
          'createdAt': '2026-10-23T11:10:00.000Z',
        },
      ],
    };

    final update = await repository.fetchDailyUpdate('u1');
    final comments = await repository.fetchDailyUpdateComments('u1');

    expect(update.isReviewed, isTrue);
    expect(comments.map((comment) => comment.isFromHR), [true, false]);
    expect(comments.first.authorName, 'Hana HR');
    expect(api.gets, contains(ApiConfig.dailyUpdateById('u1')));
    expect(api.gets, contains(ApiConfig.dailyUpdateComments('u1')));
  });

  test('posts a staff reply with the selected HR parentId', () async {
    api.responses[ApiConfig.dailyUpdateComments('u1')] = {
      'success': true,
      'data': {
        '_id': 'reply1',
        'parentId': 'hr1',
        'text': 'Updated the report.',
        'authorRole': 'STAFF',
      },
    };

    final reply = await repository.replyToDailyUpdate(
      'u1',
      ' Updated the report. ',
      parentId: 'hr1',
    );

    expect(api.posts.single.$1, ApiConfig.dailyUpdateComments('u1'));
    expect(api.posts.single.$2,
        {'text': 'Updated the report.', 'parentId': 'hr1'});
    expect(reply.parentId, 'hr1');
    expect(reply.isFromHR, isFalse);
  });

  test('reads unread count and feedback summary using backend values',
      () async {
    api.responses[ApiConfig.dailyUpdateUnreadCount] = {
      'success': true,
      'data': {'unreadFeedbackCount': 3},
    };
    api.responses[ApiConfig.dailyUpdateSummary] = {
      'success': true,
      'data': {
        'totalUpdates': 8,
        'pending': 3,
        'reviewed': 5,
        'newFeedback': 3,
      },
    };

    expect(await repository.fetchDailyUpdateUnreadCount(), 3);
    final summary = await repository.fetchDailyUpdateSummary();
    expect(summary.totalUpdates, 8);
    expect(summary.pending, 3);
    expect(summary.reviewed, 5);
    expect(summary.newFeedback, 3);
    expect(api.gets, contains(ApiConfig.dailyUpdateUnreadCount));
    expect(api.gets, contains(ApiConfig.dailyUpdateSummary));
  });

  test('rejects the obsolete unreadCount key as malformed backend data',
      () async {
    api.responses[ApiConfig.dailyUpdateUnreadCount] = {
      'success': true,
      'data': {'unreadCount': 3},
    };
    await expectLater(
      repository.fetchDailyUpdateUnreadCount(),
      throwsA(isA<FormatException>()),
    );
  });

  test('marks seen and supports empty conversations and API errors', () async {
    api.responses[ApiConfig.dailyUpdateComments('u1')] = {
      'success': true,
      'data': <dynamic>[],
    };
    expect(await repository.fetchDailyUpdateComments('u1'), isEmpty);

    await repository.markDailyUpdateFeedbackSeen('u1');
    expect(api.posts.single.$1, ApiConfig.dailyUpdateFeedbackSeen('u1'));

    api.responses[ApiConfig.dailyUpdateUnreadCount] = {
      'success': false,
      'message': 'Feedback service unavailable',
    };
    await expectLater(
      repository.fetchDailyUpdateUnreadCount(),
      throwsA(predicate((error) =>
          error.toString().contains('Feedback service unavailable'))),
    );
  });
}
