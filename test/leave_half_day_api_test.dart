import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hr_core/config/api_config.dart';
import 'package:hr_core/hr_repository.dart';
import 'package:hr_core/models.dart';
import 'package:hr_core/services/api_service.dart';
import 'package:hr_core/storage/token_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const baseUrl = 'https://staffhub.test/api';

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await TokenStorage.saveToken('staff-token');
    ApiConfig.setBaseUrl(baseUrl);
  });

  tearDown(() => ApiConfig.resetBaseUrl());

  for (final session in ['FORENOON', 'AFTERNOON']) {
    test('half-day $session request is sent and retained from API response',
        () async {
      final adapter = _LeaveAdapter(session: session);
      final repository = HRRepositoryImpl(api: _api(adapter));

      await repository.requestLeave(
        staffId: 'client-staff-id',
        fromDate: '2026-11-30',
        toDate: '2026-11-30',
        reason: 'Recovering from a fever',
        type: 'Sick Leave',
        durationType: 'HALF_DAY',
        halfDaySession: session,
      );

      final post = adapter.requests.firstWhere((r) => r.method == 'POST');
      expect(post.uri.toString(), '$baseUrl/staff/leaves');
      expect(post.headers['Authorization'], 'Bearer staff-token');
      expect(post.data, {
        'leaveType': 'SICK',
        'startDate': '2026-11-30',
        'endDate': '2026-11-30',
        'reason': 'Recovering from a fever',
        'durationType': 'HALF_DAY',
        'halfDaySession': session,
      });
      expect(post.data, isNot(contains('staffId')));

      final fetched = adapter.requests.firstWhere((r) => r.method == 'GET');
      expect(fetched.uri.path, '/api/staff/leaves');
      expect(fetched.uri.queryParameters, {'page': '1', 'limit': '100'});

      final leave = repository.leaveRequests.value.single;
      expect(leave.durationType, 'HALF_DAY');
      expect(leave.halfDaySession, session);
      expect(leave.dayCount, 0.5);
      expect(leave.dayCountLabel, '0.5 day');

      repository.dispose();
    });
  }

  test('full-day single-date leave remains one day', () {
    final fullDay = LeaveRequest(
      id: 'leave-full-day-1',
      staffId: 'staff-1',
      fromDate: '2026-11-30',
      toDate: '2026-11-30',
      reason: 'Full-day leave',
      createdAt: DateTime(2026, 11, 30),
    );
    expect(fullDay.dayCount, 1);
    expect(fullDay.dayCountLabel, '1 day');
  });
}

ApiService _api(_LeaveAdapter adapter) =>
    ApiService(dio: Dio()..httpClientAdapter = adapter);

class _RecordedRequest {
  const _RecordedRequest(this.method, this.uri, this.headers, this.data);

  final String method;
  final Uri uri;
  final Map<String, dynamic> headers;
  final dynamic data;
}

class _LeaveAdapter implements HttpClientAdapter {
  _LeaveAdapter({this.session = 'AFTERNOON'});

  final String session;
  final requests = <_RecordedRequest>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(_RecordedRequest(
      options.method,
      options.uri,
      Map<String, dynamic>.from(options.headers),
      options.data,
    ));

    if (options.method == 'POST') {
      return _response(201, {
        'success': true,
        'data': _leaveJson(),
      });
    }
    return _response(200, {
      'success': true,
      'data': [_leaveJson()],
      'pagination': {'totalPages': 1},
    });
  }

  Map<String, dynamic> _leaveJson() => {
        '_id': 'leave-half-day-1',
        'employee': 'server-staff-id',
        'leaveType': 'SICK',
        'startDate': '2026-11-30',
        'endDate': '2026-11-30',
        'reason': 'Recovering from a fever',
        'durationType': 'HALF_DAY',
        'halfDaySession': session,
        'status': 'PENDING',
        'createdAt': '2026-11-30T08:00:00.000Z',
      };

  ResponseBody _response(int status, Map<String, dynamic> body) =>
      ResponseBody.fromString(jsonEncode(body), status, headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      });

  @override
  void close({bool force = false}) {}
}
