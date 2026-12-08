import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hr_core/config/api_config.dart';
import 'package:hr_core/core/api/api_exception.dart';
import 'package:hr_core/hr_repository.dart';
import 'package:hr_core/services/api_service.dart';
import 'package:hr_core/services/staff_chat_socket_service.dart';
import 'package:hr_core/storage/token_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await TokenStorage.saveTokens(
        token: 'old-access', refreshToken: 'old-refresh');
    await TokenStorage.saveWorkMode('WORK_FROM_HOME');
    ApiConfig.setBaseUrl('http://localhost/api');
    ApiService.onAccountDeactivated = null;
  });

  tearDown(() {
    ApiService.onAccountDeactivated = null;
  });

  test(
      'ACCOUNT_DEACTIVATED protected API response invokes session invalidation',
      () async {
    var invalidated = false;
    ApiService.onAccountDeactivated = () {
      invalidated = true;
      TokenStorage.clearTokens();
    };
    final dio = Dio()..httpClientAdapter = _DeactivatedResponseAdapter();

    await expectLater(ApiService(dio: dio).get('/api/staff/profile'),
        throwsA(isA<ApiException>()));

    await Future<void>.delayed(Duration.zero);
    expect(invalidated, isTrue);
    expect(await TokenStorage.hasToken(), isFalse);
    expect(await TokenStorage.getRefreshToken(), isNull);
    expect(await TokenStorage.getWorkMode(), isNull);
  });

  test('saved token is cleared when restored profile is inactive', () async {
    final repository = HRRepositoryImpl(
      api: ApiService(
        dio: Dio()..httpClientAdapter = _InactiveProfileAdapter(),
      ),
    );

    final staff = await repository.fetchProfile();

    expect(staff.id, isEmpty);
    expect(repository.currentUser.value, isNull);
    expect(await TokenStorage.hasToken(), isFalse);
    expect(await TokenStorage.getRefreshToken(), isNull);
    expect(await TokenStorage.getWorkMode(), isNull);
  });

  group('Staff account deactivation event', () {
    test('matches the current employee identity, including nested payloads',
        () {
      expect(
        StaffChatSocketService.payloadMatchesStaff(
          {
            'data': {
              'employee': {'_id': 'employee-1'}
            }
          },
          {'employee-1', 'auth-1'},
        ),
        isTrue,
      );
    });

    test('ignores an event for a different staff member', () {
      expect(
        StaffChatSocketService.payloadMatchesStaff(
          {'staffId': 'employee-2'},
          {'employee-1', 'auth-1'},
        ),
        isFalse,
      );
    });

    test('emits the account deactivation payload to registered listeners', () {
      final socket = StaffChatSocketService()..isTestMode = true;
      Map<String, dynamic>? received;
      final remove = socket.addAccountDeactivatedListener((payload) {
        received = payload;
      });
      socket.emitTestAccountDeactivated({'employeeId': 'employee-1'});
      expect(received?['employeeId'], 'employee-1');
      remove();
      socket.reset();
    });
  });
}

class _DeactivatedResponseAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    return ResponseBody.fromString(
      '{"success":false,"code":"ACCOUNT_DEACTIVATED","message":"Account deactivated"}',
      403,
      headers: {
        Headers.contentTypeHeader: ['application/json']
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _InactiveProfileAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    return ResponseBody.fromString(
      '{"success":true,"data":{"employeeId":"staff-1","status":"INACTIVE"}}',
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json']
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
