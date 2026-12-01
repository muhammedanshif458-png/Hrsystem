import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hr_core/config/api_config.dart';
import 'package:hr_core/hr_repository.dart';
import 'package:hr_core/models.dart';
import 'package:hr_core/services/api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Profile API Integration Tests', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      ApiConfig.setBaseUrl('https://staffhub.test/api');
    });

    test('Parse GET /staff/profile response into Staff model', () {
      final jsonResponse = {
        "success": true,
        "data": {
          "employeeId": "EMP1005",
          "firstName": "Mark",
          "department": "Sales"
        }
      };
      
      final data = jsonResponse['data'] as Map<String, dynamic>;
      
      final staff = const Staff().copyWith(
        id: data['employeeId'],
        name: data['firstName'],
        department: data['department'],
      );

      expect(staff.id, 'EMP1005');
      expect(staff.name, 'Mark');
      expect(staff.department, 'Sales');
    });

    test('Construct PUT /staff/profile request body', () {
      final phone = '+1122334455';
      final address = '123 New Street';
      
      final body = <String, dynamic>{};
      if (phone.isNotEmpty) body['phone'] = phone;
      if (address.isNotEmpty) body['address'] = address;

      expect(body, {
        'phone': '+1122334455',
        'address': '123 New Street',
      });
    });

    test('fetchProfile maps API work email and phone number onto logged-in staff',
        () async {
      final repository = HRRepositoryImpl(
        api: ApiService(
          dio: Dio()..httpClientAdapter = _ProfileAdapter({
            'success': true,
            'data': {
              'employeeId': 'EMP1005',
              'firstName': 'Mark',
              'email': 'mark@lysoftware.com',
              'phoneNumber': '+91 98765 43210',
              'department': 'Sales',
            },
          }),
        ),
      );
      await repository.switchUserDirect(const Staff(
        id: 'EMP1005',
        email: 'login@lysoftware.com',
        phoneNumber: '+91 11111 11111',
      ));

      final profile = await repository.fetchProfile();

      expect(profile.email, 'mark@lysoftware.com');
      expect(profile.phoneNumber, '+91 98765 43210');
    });

    test('fetchProfile keeps logged-in contact values when API fields are absent',
        () async {
      final repository = HRRepositoryImpl(
        api: ApiService(
          dio: Dio()..httpClientAdapter = _ProfileAdapter({
            'success': true,
            'data': {
              'employeeId': 'EMP1005',
              'firstName': 'Mark',
              'department': 'Sales',
            },
          }),
        ),
      );
      await repository.switchUserDirect(const Staff(
        id: 'EMP1005',
        email: 'login@lysoftware.com',
        phoneNumber: '+91 11111 11111',
      ));

      final profile = await repository.fetchProfile();

      expect(profile.email, 'login@lysoftware.com');
      expect(profile.phoneNumber, '+91 11111 11111');
    });
  });
}

class _ProfileAdapter implements HttpClientAdapter {
  _ProfileAdapter(this.response);

  final Map<String, dynamic> response;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    return ResponseBody.fromString(
      jsonEncode(response),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
