// ─── hr_repository.dart ───────────────────────────────────────────────────────
// Converted from Kotlin HRRepository interface + HRRepositoryImpl
// Uses ValueNotifier<T> in place of Kotlin StateFlow<T>.
// Firebase calls are stubbed (no firebase_firestore dependency required to run).

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'models.dart';
import 'date_time_utils.dart';
import 'services/api_service.dart';
import 'config/api_config.dart';
import 'core/api/api_exception.dart';
import 'storage/token_storage.dart';

// ─── Interface (abstract class) ───────────────────────────────────────────────

abstract class HRRepository {
  ValueNotifier<Staff?> get currentUser;
  ValueNotifier<List<Staff>> get staffList;
  ValueNotifier<List<Attendance>> get attendanceList;
  ValueNotifier<List<StaffSignInRecord>> get staffSignInRecords;
  ValueNotifier<List<TaskItem>> get tasksList;
  ValueNotifier<List<DailyUpdate>> get dailyUpdatesList;
  ValueNotifier<List<LeaveRequest>> get leaveRequests;
  ValueNotifier<List<ResignationRequest>> get resignationRequests;
  ValueNotifier<bool> get isFirebaseConnected;

  Future<Staff> signIn(String email, String password,
      {String workMode = 'OFFICE', String? department});
  Future<void> recordStaffSignIn(StaffSignInRecord record);
  Future<void> switchUserDirect(Staff staff);
  void signOut();
  Future<String> sendPasswordReset(String email);

  Future<Staff> addStaff({
    required String name,
    required String email,
    required String phoneNumber,
    required String department,
    required String role,
    required String joinDate,
  });

  Future<void> updateStaff(Staff staff);
  Future<void> markStaffResigned(String staffId, String resignedDate);
  Future<Staff> fetchProfile();
  Future<void> updateProfile({String? phone, String? address});

  Future<void> fetchStaffAttendance();
  Future<Attendance> fetchAttendanceDetail(String attendanceId);
  Future<void> clearAttendanceHistory();
  Future<Attendance> checkIn(String staffId);
  Future<void> checkOut(String attendanceId);
  Future<void> toggleBreak(String attendanceId, {String? breakType});
  Future<void> requestLeave(
      {required String staffId,
      required String fromDate,
      required String toDate,
      required String reason,
      String type = 'Casual Leave',
      String durationType = 'FULL_DAY',
      String? halfDaySession,
      String? documentName,
      String? documentUrl,
      Uint8List? documentBytes});
  Future<Uint8List> downloadDocument(String documentUrlOrId);
  Future<void> reviewLeave(String requestId, bool approved);
  Future<void> fetchStaffLeaves();
  Future<void> deleteLeaveRequest(String requestId);
  Future<void> requestResignation(
      {required String staffId,
      required String lastWorkingDate,
      required String reason});
  Future<void> reviewResignation(String requestId, bool approved);

  Future<TaskItem> assignTask({
    required String staffId,
    required String department,
    required String description,
    required String dueDate,
  });

  Future<void> updateTaskStatus(String taskId, String status);

  /// Fetch this staff member's daily updates from the backend.
  Future<void> fetchDailyUpdates();

  /// Fetch company-wide birthdays occurring today for the authenticated user.
  Future<List<BirthdayEmployee>> fetchTodaysBirthdays();

  /// Submit a new daily update for this staff member.
  /// [title] and [text] are validated before sending.
  Future<DailyUpdate> submitDailyUpdate(String title, String text);

  /// Edits one of the signed-in staff member's own daily updates in place.
  Future<DailyUpdate> updateDailyUpdate(String id, String title, String text);

  // ── Daily update review & HR feedback ──
  /// Own updates with review status, comments and unread count.
  /// [reviewStatus] is 'PENDING', 'REVIEWED' or null for all.
  Future<List<DailyUpdate>> fetchMyDailyUpdates({String? reviewStatus});
  Future<DailyUpdate> fetchDailyUpdate(String id);
  Future<List<DailyUpdateComment>> fetchDailyUpdateComments(String id);

  /// Reply to HR (allowed only after HR has commented on the update).
  Future<DailyUpdateComment> replyToDailyUpdate(String id, String text,
      {String? parentId});
  Future<DailyUpdateComment> editDailyUpdateReply(
      String id, String commentId, String text);
  Future<void> deleteDailyUpdateReply(String id, String commentId);

  /// Clears the unread HR feedback badge for one update.
  Future<void> markDailyUpdateFeedbackSeen(String id);
  Future<int> fetchDailyUpdateUnreadCount();
  Future<DailyUpdateSummary> fetchDailyUpdateSummary();

  /// Real-time department chat messages stream / value notifier
  ValueNotifier<List<StaffChatMessage>> get departmentChatMessages;

  /// Fetch department messages for the authenticated staff member's department
  /// or explicitly for [departmentKey] if provided.
  Future<List<StaffChatMessage>> fetchDepartmentMessages({
    String? departmentKey,
    int page = 1,
    int limit = 50,
  });

  Future<int> fetchDepartmentChatUnreadCount({String? departmentKey});

  Future<void> markDepartmentMessagesRead(List<String> messageIds,
      {String? departmentKey});

  Future<StaffChatSearchPage> searchDepartmentMessages({
    required String departmentKey,
    required String query,
    int page = 1,
    int limit = 30,
  });

  Future<void> clearDepartmentMessages({required String departmentKey});

  /// Send a message from the authenticated staff member to their department conversation.
  Future<StaffChatMessage> sendDepartmentMessage(
    String text, {
    String? departmentKey,
    String? clientMessageId,
  });

  /// Delete a message for the local user only
  Future<void> deleteDepartmentMessageForMe(String messageId,
      {required String departmentKey});

  /// Delete a message for everyone (if authorized)
  Future<void> deleteDepartmentMessageForEveryone(String messageId,
      {required String departmentKey});
}

class StaffChatSearchPage {
  const StaffChatSearchPage({required this.messages, required this.hasMore});
  final List<StaffChatMessage> messages;
  final bool hasMore;
}

// ─── Implementation ───────────────────────────────────────────────────────────

class HRRepositoryImpl implements HRRepository {
  late final Future<void> _attendanceRestored;
  final ApiService _api;

  HRRepositoryImpl({ApiService? api}) : _api = api ?? ApiService() {
    _seedInitialData();
    _attendanceRestored = _restoreAttendance();
  }

  @override
  final currentUser = ValueNotifier<Staff?>(null);
  @override
  final staffList = ValueNotifier<List<Staff>>([]);
  @override
  final attendanceList = ValueNotifier<List<Attendance>>([]);
  @override
  final staffSignInRecords = ValueNotifier<List<StaffSignInRecord>>([]);
  @override
  final tasksList = ValueNotifier<List<TaskItem>>([]);
  @override
  final dailyUpdatesList = ValueNotifier<List<DailyUpdate>>([]);
  @override
  final leaveRequests = ValueNotifier<List<LeaveRequest>>([]);
  @override
  final resignationRequests = ValueNotifier<List<ResignationRequest>>([]);
  @override
  final isFirebaseConnected = ValueNotifier<bool>(false);
  @override
  final departmentChatMessages = ValueNotifier<List<StaffChatMessage>>([]);

  String _requireDepartmentKey(String? requestedDepartment) {
    final authenticatedDepartment = currentUser.value?.department;
    final department = requestedDepartment ?? authenticatedDepartment;
    if (department == null ||
        department.trim().isEmpty ||
        department.trim().toLowerCase() == Department.all.toLowerCase()) {
      throw const FormatException(
          'Authenticated staff department is unavailable.');
    }
    final key = canonicalDepartmentKey(department);
    if (key.isEmpty || key == Department.all.toLowerCase()) {
      throw const FormatException('Authenticated staff department is invalid.');
    }
    if (requestedDepartment != null &&
        authenticatedDepartment != null &&
        canonicalDepartmentKey(authenticatedDepartment) != key) {
      throw const FormatException(
          'Requested department does not match the authenticated profile.');
    }
    return key;
  }

  void _seedInitialData() {
    final today = DateTimeUtils.getTodayIsoDate();

    final hrManager = Staff(
      id: 'staff_1',
      name: 'Anita Rao',
      email: 'anita.rao@company.com',
      phoneNumber: '',
      department: Department.tech,
      role: Role.hrManager,
      joinDate: '2024-01-15',
      status: Status.active,
      onLeaveToday: true,
    );
    final techLead = Staff(
      id: 'staff_2',
      name: 'Arjun Desai',
      email: 'arjun.desai@company.com',
      phoneNumber: '',
      department: Department.tech,
      role: Role.staff,
      joinDate: '2024-02-01',
      status: Status.active,
      onLeaveToday: true,
    );
    final techDev = Staff(
      id: 'staff_3',
      name: 'Meera Iyer',
      email: 'meera.iyer@company.com',
      phoneNumber: '',
      department: Department.tech,
      role: Role.staff,
      joinDate: '2024-03-10',
      status: Status.active,
      onLeaveToday: true,
    );
    final telecallingLead = Staff(
      id: 'staff_4',
      name: 'Priya Nair',
      email: 'priya.nair@company.com',
      phoneNumber: '',
      department: Department.telecalling,
      role: Role.staff,
      joinDate: '2024-04-12',
      status: Status.active,
      onLeaveToday: false,
    );
    final telecallingAgent = Staff(
      id: 'staff_5',
      name: 'Rahul Menon',
      email: 'rahul.menon@company.com',
      phoneNumber: '',
      department: Department.telecalling,
      role: Role.staff,
      joinDate: '2024-05-20',
      status: Status.active,
      onLeaveToday: true,
    );
    final resignedStaff = Staff(
      id: 'staff_7',
      name: 'Vikram Shah',
      email: 'vikram.shah@company.com',
      phoneNumber: '',
      department: Department.tech,
      role: Role.staff,
      joinDate: '2024-04-10',
      status: Status.resigned,
      onLeaveToday: false,
      resignedDate: '2026-09-01',
    );
    final onLeaveStaff = Staff(
      id: 'staff_6',
      name: 'Sneha Kapoor',
      email: 'sneha.kapoor@company.com',
      phoneNumber: '',
      department: Department.telecalling,
      role: Role.staff,
      joinDate: '2024-06-15',
      status: Status.active,
      onLeaveToday: true,
    );

    staffList.value = [
      hrManager,
      techLead,
      techDev,
      telecallingLead,
      telecallingAgent,
      onLeaveStaff,
      resignedStaff,
    ];

    // Attendance
    attendanceList.value = [
      Attendance(
        id: 'att_2',
        staffId: telecallingLead.id,
        date: today,
        checkInTime: '10:26 AM',
        workedDuration: '5h 00m',
        breakDuration: '1 · 0h 00m',
        isLate: true,
      ),
    ];

    // Tasks
    tasksList.value = [];

    // Daily Updates: seeded from backend on demand; start empty.
    dailyUpdatesList.value = [];
    leaveRequests.value = [];
  }

  // ── Auth ──────────────────────────────────────────────────────────────────

  @override
  Future<Staff> signIn(String email, String password,
      {String workMode = 'OFFICE', String? department}) async {
    final trimmedEmail = email.trim().toLowerCase();
    final trimmedPassword = password.trim();

    if (trimmedEmail.isEmpty || !trimmedEmail.contains('@')) {
      throw Exception('Please enter a valid work email.');
    }
    if (trimmedPassword.isEmpty) {
      throw Exception('Please enter your password.');
    }

    if (workMode != 'OFFICE' && workMode != 'WORK_FROM_HOME') {
      throw Exception('Please select a valid work mode.');
    }

    try {
      final body = <String, dynamic>{
        'email': trimmedEmail,
        'password': trimmedPassword,
        'workMode': workMode,
        if (department != null && department.trim().isNotEmpty)
          'department': department.trim(),
      };
      final response = await _api.post(
        ApiConfig.login,
        body: body,
        requiresAuth: false,
      );

      if (response is! Map<String, dynamic> || response['success'] != true) {
        final message =
            (response is Map ? response['message']?.toString() : null) ??
                'Login failed. Please verify your credentials.';
        throw Exception(message);
      }

      final data = response['data'] as Map<String, dynamic>?;
      if (data == null) {
        throw Exception('Malformed login response: missing data object.');
      }

      final userMap = data['user'] as Map<String, dynamic>? ?? {};
      final rawRole = (userMap['role'] ?? '').toString().toUpperCase();

      if (userMap['isActive'] == false) {
        await TokenStorage.clearTokens();
        throw Exception(
            'Your account has been deactivated. Please contact HR.');
      }

      // Check role: Only staff accounts may sign in to the Staff Portal
      if (rawRole != 'STAFF' && rawRole != 'EMPLOYEE') {
        await TokenStorage.clearTokens();
        throw Exception(
            'Access denied: Only staff accounts can access the Staff Portal.');
      }

      final empMap = (userMap['employee'] is Map<String, dynamic>)
          ? userMap['employee'] as Map<String, dynamic>
          : (userMap['employee'] is Map
              ? Map<String, dynamic>.from(userMap['employee'] as Map)
              : null);

      final staffId = empMap?['employeeId']?.toString() ??
          empMap?['_id']?.toString() ??
          userMap['_id']?.toString() ??
          '';

      final firstName = empMap?['firstName']?.toString() ??
          userMap['firstName']?.toString() ??
          '';
      final lastName = empMap?['lastName']?.toString() ??
          userMap['lastName']?.toString() ??
          '';
      final fullName = ('$firstName $lastName').trim();
      final staffName = fullName.isNotEmpty
          ? fullName
          : (userMap['name']?.toString() ?? 'Staff Member');

      final rawDept = (empMap?['department'] ?? userMap['department'] ?? '')
          .toString()
          .trim();
      final staffDept = rawDept;

      // Department guard: Verify returned staff department matches selected department
      if (department != null && department.trim().isNotEmpty) {
        final selectedKey = canonicalDepartmentKey(department);
        final userKey = canonicalDepartmentKey(staffDept);
        final matches = (selectedKey.isNotEmpty && selectedKey == userKey) ||
            staffDept.trim().toLowerCase() == department.trim().toLowerCase();
        if (!matches) {
          await TokenStorage.clearTokens();
          final actualDept = userKey == 'tech'
              ? 'Tech'
              : (userKey == 'telecalling'
                  ? 'Telecalling'
                  : (staffDept.isNotEmpty ? staffDept : 'another'));
          throw Exception(
              'This account is registered under the $actualDept department. Please switch to the $actualDept workspace to sign in.');
        }
      }

      // Only persist session and tokens after passing all guards
      final token = data['accessToken']?.toString() ?? '';
      final refreshToken = data['refreshToken']?.toString();
      if (token.isNotEmpty) {
        await TokenStorage.saveTokens(token: token, refreshToken: refreshToken);
      }
      final savedWorkMode = _canonicalWorkMode(data['workMode'] ?? workMode);
      await TokenStorage.saveWorkMode(savedWorkMode);

      final staffStatus =
          (empMap?['status']?.toString().toUpperCase() == 'INACTIVE' ||
                  empMap?['status']?.toString().toUpperCase() == 'TERMINATED')
              ? Status.resigned
              : Status.active;

      final rawSchedule = empMap?['schedule'] ??
          empMap?['scheduleSnapshot'] ??
          userMap['schedule'];
      final rawShift = empMap?['shift'] ?? userMap['shift'];

      final staff = Staff(
        id: staffId,
        authUserId: userMap['_id']?.toString(),
        chatSenderId: empMap?['_id']?.toString(),
        name: staffName,
        email: userMap['email']?.toString() ?? trimmedEmail,
        phoneNumber:
            empMap?['phone']?.toString() ?? userMap['phone']?.toString() ?? '',
        address: empMap?['address']?.toString() ?? '',
        department: staffDept,
        role: Role.staff,
        joinDate: empMap?['joiningDate'] != null
            ? empMap!['joiningDate'].toString().split('T').first
            : DateTime.now().toString().split(' ').first,
        status: staffStatus,
        onLeaveToday: empMap?['status']?.toString().toUpperCase() == 'ON_LEAVE',
        schedule:
            rawSchedule is Map ? Map<String, dynamic>.from(rawSchedule) : null,
        shift: rawShift?.toString(),
      );

      currentUser.value = staff;

      // Update local staffList so UI screens find the logged-in staff member
      final list = List<Staff>.from(staffList.value);
      final idx = list.indexWhere((s) =>
          s.id == staff.id ||
          s.email.toLowerCase() == staff.email.toLowerCase());
      if (idx != -1) {
        list[idx] = staff;
      } else {
        list.add(staff);
      }
      staffList.value = list;

      return staff;
    } on ApiException catch (e) {
      final responseData = e.data;
      final errorCode = responseData is Map
          ? (responseData['code'] ??
                  responseData['errorCode'] ??
                  (responseData['error'] is Map
                      ? responseData['error']['code']
                      : null))
              ?.toString()
              .toUpperCase()
          : null;
      if (errorCode == 'ACCOUNT_DEACTIVATED') {
        await TokenStorage.clearTokens();
        throw Exception(
            'Your account has been deactivated. Please contact HR.');
      }
      if (e.statusCode == 401) {
        final lower = e.message.toLowerCase();
        if (lower.contains('department') ||
            lower.contains('division') ||
            lower.contains('workspace') ||
            lower.contains('cannot sign in') ||
            lower.contains('belongs to') ||
            lower.contains('mismatch') ||
            lower.contains('not authorized')) {
          throw Exception(e.message);
        }
        throw Exception('Invalid email or password.');
      } else if (e.statusCode == 403) {
        throw Exception(e.message);
      } else if (e.statusCode == 404) {
        throw Exception(
            'Account not found or not linked to an employee profile.');
      } else if (e.statusCode == 422) {
        throw Exception(e.message);
      }
      throw Exception(e.message);
    } catch (e) {
      if (e is Exception) rethrow;
      throw Exception(e.toString());
    }
  }

  @override
  Future<void> recordStaffSignIn(StaffSignInRecord record) async {
    staffSignInRecords.value = [record, ...staffSignInRecords.value];
  }

  String _canonicalWorkMode(dynamic raw) {
    final value = raw
        ?.toString()
        .trim()
        .toUpperCase()
        .replaceAll('-', '_')
        .replaceAll(' ', '_');
    return value == 'WORK_FROM_HOME' ? 'WORK_FROM_HOME' : 'OFFICE';
  }

  @override
  Future<void> switchUserDirect(Staff staff) async {
    currentUser.value = staff;
  }

  @override
  Future<Staff> fetchProfile() async {
    try {
      final response = await _api.get(ApiConfig.staffProfile);
      if (response['success'] == true) {
        final data = response['data'];
        if (data is Map) {
          final status = (data['status'] ?? data['employeeStatus'])
              ?.toString()
              .trim()
              .toUpperCase();
          if (data['isActive'] == false ||
              data['deleted'] == true ||
              status == 'INACTIVE' ||
              status == 'TERMINATED' ||
              status == 'DELETED') {
            currentUser.value = null;
            ApiService.onAccountDeactivated?.call();
            await TokenStorage.clearTokens();
            return const Staff();
          }
        }
        final backendWorkMode = data is Map ? data['workMode'] : null;
        if (backendWorkMode != null) {
          await TokenStorage.saveWorkMode(_canonicalWorkMode(backendWorkMode));
        }
        final rawSchedule = data['schedule'] ?? data['scheduleSnapshot'];
        final rawShift = data['shift']?.toString();
        final rawDepartment =
            data is Map ? data['department'] ?? data['departmentName'] : null;
        final profileEmail = data is Map
            ? (data['email'] ?? data['workEmail'])?.toString().trim()
            : null;
        final profilePhone = data is Map
            ? (data['phoneNumber'] ?? data['phone'])?.toString().trim()
            : null;
        final resolvedDepartment = rawDepartment is Map
            ? (rawDepartment['name'] ??
                        rawDepartment['departmentName'] ??
                        rawDepartment['_id'] ??
                        rawDepartment['id'])
                    ?.toString()
                    .trim() ??
                ''
            : rawDepartment?.toString().trim() ?? '';
        final updatedStaff = currentUser.value?.copyWith(
              id: data['employeeId'] ?? currentUser.value?.id,
              // /staff/profile returns the employee document. On restored
              // sessions this Mongo _id is needed to match chat senderId.
              chatSenderId:
                  data['_id']?.toString() ?? currentUser.value?.chatSenderId,
              name: data['firstName'] ?? currentUser.value?.name,
              email: profileEmail?.isNotEmpty == true
                  ? profileEmail
                  : currentUser.value?.email,
              phoneNumber: profilePhone?.isNotEmpty == true
                  ? profilePhone
                  : currentUser.value?.phoneNumber,
              department: resolvedDepartment.isNotEmpty
                  ? resolvedDepartment
                  : currentUser.value?.department ?? '',
              schedule: rawSchedule is Map
                  ? Map<String, dynamic>.from(rawSchedule)
                  : currentUser.value?.schedule,
              shift: rawShift ?? currentUser.value?.shift,
            ) ??
            Staff(
              id: data['employeeId'] ?? '',
              chatSenderId: data['_id']?.toString(),
              name: data['firstName'] ?? '',
              email: profileEmail ?? '',
              phoneNumber: profilePhone ?? '',
              department: resolvedDepartment,
              schedule: rawSchedule is Map
                  ? Map<String, dynamic>.from(rawSchedule)
                  : null,
              shift: rawShift,
            );
        currentUser.value = updatedStaff;
        return updatedStaff;
      }
    } catch (e) {
      debugPrint('fetchProfile error: $e');
    }
    return currentUser.value ?? const Staff();
  }

  @override
  Future<void> updateProfile({String? phone, String? address}) async {
    final body = <String, dynamic>{};
    if (phone != null) body['phone'] = phone;
    if (address != null) body['address'] = address;
    try {
      final response = await _api.put(ApiConfig.staffProfile, body: body);
      if (response['success'] == true) {
        await fetchProfile();
      }
    } catch (e) {
      debugPrint('updateProfile error: $e');
      rethrow;
    }
  }

  @override
  void signOut() {
    currentUser.value = null;
    TokenStorage.clearTokens();
  }

  @override
  Future<String> sendPasswordReset(String email) async {
    final trimmed = email.trim();
    if (trimmed.isEmpty || !trimmed.contains('@')) {
      throw Exception('Please enter a valid email address.');
    }
    return 'Password reset link sent to $trimmed. Please check your inbox.';
  }

  // ── Staff CRUD ────────────────────────────────────────────────────────────

  @override
  Future<Staff> addStaff({
    required String name,
    required String email,
    required String phoneNumber,
    required String department,
    required String role,
    required String joinDate,
  }) async {
    final trimmedName = name.trim();
    final trimmedEmail = email.trim();
    final trimmedPhone = phoneNumber.trim();

    if (trimmedName.isEmpty || trimmedEmail.isEmpty || trimmedPhone.isEmpty) {
      throw Exception('Name, email, and phone number cannot be empty.');
    }
    if (staffList.value.any(
      (s) => s.email.toLowerCase() == trimmedEmail.toLowerCase(),
    )) {
      throw Exception('Staff member with this email already exists.');
    }

    final newStaff = Staff(
      id: 'staff_${DateTime.now().millisecondsSinceEpoch.toRadixString(16)}',
      name: trimmedName,
      email: trimmedEmail,
      phoneNumber: trimmedPhone,
      department: department,
      role: role,
      joinDate:
          joinDate.isNotEmpty ? joinDate : DateTimeUtils.getTodayIsoDate(),
      status: Status.active,
    );

    staffList.value = [...staffList.value, newStaff];
    return newStaff;
  }

  @override
  Future<void> updateStaff(Staff staff) async {
    staffList.value =
        staffList.value.map((s) => s.id == staff.id ? staff : s).toList();
    if (currentUser.value?.id == staff.id) {
      currentUser.value = staff;
    }
  }

  @override
  Future<void> markStaffResigned(String staffId, String resignedDate) async {
    final date = resignedDate.isNotEmpty
        ? resignedDate
        : DateTimeUtils.getTodayIsoDate();
    staffList.value = staffList.value.map((s) {
      if (s.id == staffId) {
        return s.copyWith(status: Status.resigned, resignedDate: date);
      }
      return s;
    }).toList();
  }

  // ── Attendance ────────────────────────────────────────────────────────────

  @override
  Future<void> fetchStaffAttendance() async {
    try {
      final response = await _api.get(ApiConfig.attendance);
      if (response is! Map ||
          response['success'] != true ||
          response['data'] is! List) {
        throw const FormatException(
            'Malformed attendance response from server.');
      }
      attendanceList.value = (response['data'] as List).map((e) {
        if (e is! Map)
          throw const FormatException(
              'Malformed attendance record from server.');
        return Attendance.fromJson(
          Map<String, dynamic>.from(e),
          staffId: currentUser.value?.id,
        );
      }).toList();
      await _saveAttendance();
    } catch (e) {
      debugPrint('fetchStaffAttendance error: $e');
      rethrow;
    }
  }

  @override
  Future<Attendance> fetchAttendanceDetail(String attendanceId) async {
    try {
      final response = await _api.get(ApiConfig.attendanceDetail(attendanceId));
      if (response is! Map ||
          response['success'] != true ||
          response['data'] is! Map) {
        throw const FormatException(
            'Malformed attendance detail response from server.');
      }
      return Attendance.fromJson(
        Map<String, dynamic>.from(response['data'] as Map),
        staffId: currentUser.value?.id,
      );
    } catch (e) {
      debugPrint('fetchAttendanceDetail error: $e');
      rethrow;
    }
  }

  @override
  Future<void> clearAttendanceHistory() async {
    try {
      // Find active session for today if any (ongoing shift must not be cleared)
      Attendance? activeSession;
      for (final a in attendanceList.value) {
        if (a.isOngoing) {
          activeSession = a;
          break;
        }
      }
      dynamic response;
      try {
        response = await _api.delete(ApiConfig.attendanceClearHistory);
      } catch (_) {
        response =
            await _api.post(ApiConfig.attendanceClearHistoryPost, body: {});
      }
      if (response is! Map || response['success'] != true) {
        throw const FormatException(
            'Server did not confirm attendance history clearing.');
      }
      await fetchStaffAttendance();
      if (activeSession != null &&
          !attendanceList.value.any((a) => a.id == activeSession!.id)) {
        attendanceList.value = [activeSession, ...attendanceList.value];
        await _saveAttendance();
      }
    } catch (e) {
      debugPrint('clearAttendanceHistory error: $e');
      rethrow;
    }
  }

  @override
  Future<Attendance> checkIn(String staffId) async {
    try {
      final response = await _api.post(ApiConfig.attendanceCheckIn, body: {});
      if (response is! Map ||
          response['success'] != true ||
          response['data'] is! Map) {
        throw const FormatException('Malformed check-in response from server.');
      }
      final returned = Attendance.fromJson(
        Map<String, dynamic>.from(response['data'] as Map),
        staffId: currentUser.value?.id ?? staffId,
      );
      // Attendance GET is the authoritative refreshed record; never classify late locally.
      await fetchStaffAttendance();
      final refreshed = attendanceList.value
          .where((record) =>
              (returned.id.isNotEmpty && record.id == returned.id) ||
              (returned.id.isEmpty &&
                  record.isToday &&
                  (record.staffId.isEmpty ||
                      record.staffId == (currentUser.value?.id ?? staffId))))
          .firstOrNull;
      return refreshed ?? returned;
    } on ApiException catch (e) {
      if (e.statusCode == 400 &&
          e.message.toLowerCase().contains('already checked in')) {
        await fetchStaffAttendance();
      }
      rethrow;
    } catch (e) {
      debugPrint('checkIn error: $e');
      rethrow;
    }
  }

  @override
  Future<void> checkOut(String attendanceId) async {
    try {
      final response = await _api.post(ApiConfig.attendanceCheckOut, body: {});
      if (response is! Map || response['success'] != true) {
        final message =
            response is Map ? response['message']?.toString() : null;
        throw ApiException(
            statusCode: null,
            message: message ?? 'Check-out was not confirmed by the server.');
      }
      await fetchStaffAttendance();
    } on ApiException catch (e) {
      if (e.statusCode == 400 &&
          e.message.toLowerCase().contains('already checked out')) {
        await fetchStaffAttendance();
      }
      rethrow;
    } catch (e) {
      debugPrint('checkOut error: $e');
      rethrow;
    }
  }

  @override
  Future<void> toggleBreak(String attendanceId, {String? breakType}) async {
    await _attendanceRestored;
    final found =
        attendanceList.value.where((a) => a.id == attendanceId).toList();
    if (found.isEmpty) throw Exception('Attendance record not found.');
    final a = found.first;
    if (a.date != DateTimeUtils.getTodayIsoDate())
      throw Exception('Breaks can only be recorded for today.');
    if (a.checkOutTime != null)
      throw Exception('This shift is already complete.');
    if (a.checkInAt == null)
      throw Exception('Check in before starting a break.');
    final active = a.breaks.where((b) => b.isActive).toList();
    if (active.isNotEmpty) {
      if (breakType != null && breakType != active.first.breakType) {
        throw Exception('End the active break before starting another break.');
      }
      final response = await _api.post(
        ApiConfig.attendanceBreakEnd(a.id),
        body: {'breakType': active.first.breakType},
      );
      _validateBreakResponse(response, 'end');
    } else {
      final selectedType = breakType;
      if (selectedType == null ||
          !AttendanceBreakSchedule.types.contains(selectedType)) {
        throw ArgumentError.value(
            breakType, 'breakType', 'Choose one of the configured breaks.');
      }
      if (a.breaks.any((item) =>
          item.breakType == selectedType ||
          (selectedType == 'tea_break_1' && item.breakType == 'morning') ||
          (selectedType == 'tea_break_2' && item.breakType == 'afternoon'))) {
        throw Exception('This break has already been completed.');
      }
      final response = await _api.post(
        ApiConfig.attendanceBreakStart(a.id),
        body: {'breakType': selectedType},
      );
      _validateBreakResponse(response, 'start');
      if (response is Map && response['data'] is Map) {
        final d = Map<String, dynamic>.from(response['data'] as Map);
        final rawStart = d['startTime'] ?? d['breakStartedAt'];
        if (rawStart != null && rawStart.toString().isNotEmpty) {
          final bStart = DateTime.tryParse(rawStart.toString())?.toLocal();
          if (bStart != null) {
            final newBreak = AttendanceBreak(
              id: d['id']?.toString() ?? d['_id']?.toString() ?? '',
              attendanceId: d['attendanceId']?.toString() ?? a.id,
              breakType: d['breakType']?.toString() ?? selectedType,
              startTime: bStart,
              endTime: null,
            );
            final updatedBreaks = List<AttendanceBreak>.from(a.breaks)
              ..add(newBreak);
            final updatedRecord = a.copyWith(breaks: updatedBreaks);
            attendanceList.value = attendanceList.value.map((rec) {
              return rec.id == a.id ? updatedRecord : rec;
            }).toList();
            await _saveAttendance();
          }
        }
      }
    }
    // The attendance endpoint is authoritative for saved break timestamps.
    await fetchStaffAttendance();
  }

  void _validateBreakResponse(dynamic response, String operation) {
    if (response is! Map || response['success'] != true) {
      final message = response is Map ? response['message']?.toString() : null;
      throw ApiException(
          statusCode: null,
          message:
              message ?? 'The server did not confirm the break $operation.');
    }
  }

  Future<void> _restoreAttendance() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('staffhub.attendance.v1');
      if (raw == null) return;
      final rows = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
      attendanceList.value = rows.map(_attendanceFromJson).toList();
    } catch (_) {}
  }

  Future<void> _saveAttendance() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('staffhub.attendance.v1',
        jsonEncode(attendanceList.value.map(_attendanceToJson).toList()));
  }

  Map<String, dynamic> _attendanceToJson(Attendance a) => a.toJson();

  Attendance _attendanceFromJson(Map<String, dynamic> j) =>
      Attendance.fromJson(j);

  @visibleForTesting
  String mapLeaveTypeToBackend(String t) => _mapLeaveTypeToBackend(t);

  @visibleForTesting
  String mapBackendLeaveTypeToUi(String? backendType,
          {String? displayType, bool hasDoc = false}) =>
      _mapBackendLeaveTypeToUi(backendType,
          displayType: displayType, hasDoc: hasDoc);

  String _mapLeaveTypeToBackend(String t) {
    switch (t.trim().toUpperCase()) {
      case 'CASUAL LEAVE':
      case 'CASUAL':
        return 'CASUAL';
      case 'SICK LEAVE':
      case 'SICK':
        return 'SICK';
      case 'MEDICAL LEAVE':
      case 'MEDICAL':
        return 'MEDICAL';
      case 'EARNED LEAVE':
      case 'ANNUAL LEAVE':
      case 'ANNUAL':
      case 'EARNED':
        return 'ANNUAL';
      case 'UNPAID LEAVE':
      case 'UNPAID':
        return 'UNPAID';
      case 'OTHER':
        return 'OTHER';
      default:
        return 'CASUAL';
    }
  }

  String _mapBackendLeaveTypeToUi(String? backendType,
      {String? displayType, bool hasDoc = false}) {
    if (displayType != null && displayType.trim().isNotEmpty) {
      final dt = displayType.trim().toUpperCase();
      if (dt == 'SICK LEAVE' || dt == 'SICK') return 'Sick Leave';
      if (dt == 'MEDICAL LEAVE' || dt == 'MEDICAL') return 'Medical Leave';
      if (dt == 'CASUAL LEAVE' || dt == 'CASUAL') return 'Casual Leave';
      if (dt == 'EARNED LEAVE' ||
          dt == 'ANNUAL LEAVE' ||
          dt == 'EARNED' ||
          dt == 'ANNUAL') return 'Earned Leave';
      if (dt == 'UNPAID LEAVE' || dt == 'UNPAID') return 'Unpaid Leave';
      if (dt == 'OTHER') return 'Other';
    }
    switch (backendType?.trim().toUpperCase()) {
      case 'CASUAL':
        return 'Casual Leave';
      case 'SICK':
        return 'Sick Leave';
      case 'MEDICAL':
        return 'Medical Leave';
      case 'ANNUAL':
      case 'EARNED':
        return 'Earned Leave';
      case 'UNPAID':
        return 'Unpaid Leave';
      case 'OTHER':
        return 'Other';
      default:
        return backendType ?? 'Casual Leave';
    }
  }

  String _mapBackendStatusToUi(String? status) {
    switch (status?.trim().toUpperCase()) {
      case 'APPROVED':
        return LeaveStatus.approved;
      case 'REJECTED':
        return LeaveStatus.rejected;
      case 'PENDING':
        return LeaveStatus.pending;
      case 'CANCELLED':
        return 'Cancelled';
      default:
        return status ?? LeaveStatus.pending;
    }
  }

  String _formatDateForBackend(String d) {
    if (d.contains('T')) return d.split('T')[0];
    return d.trim();
  }

  @override
  Future<void> fetchStaffLeaves() async {
    try {
      final allLeavesData = <dynamic>[];
      int currentPage = 1;
      int totalPages = 1;

      do {
        final response = await _api.get(
          ApiConfig.leaves,
          queryParams: {
            'page': currentPage,
            'limit': 100,
          },
        );
        if (response is Map && response['success'] == true) {
          final data = response['data'] as List?;
          if (data != null) {
            allLeavesData.addAll(data);
          }
          final pagination = response['pagination'];
          if (pagination is Map && pagination['totalPages'] is num) {
            totalPages = (pagination['totalPages'] as num).toInt();
          } else {
            totalPages = 1;
          }
        } else if (response is List) {
          allLeavesData.addAll(response);
          totalPages = 1;
        } else {
          break;
        }
        currentPage++;
      } while (currentPage <= totalPages);

      leaveRequests.value = allLeavesData.map((e) {
        if (e is! Map) return null;
        final docName = e['documentName'] as String?;
        final docUrl = e['documentUrl'] as String?;
        final rawDoc = e['document'];
        String? docId;
        String? resolvedDocName = docName;
        if (rawDoc is Map) {
          docId = rawDoc['_id']?.toString() ?? rawDoc['id']?.toString();
          resolvedDocName ??= (rawDoc['originalName'] as String?) ??
              (rawDoc['fileName'] as String?);
        } else if (rawDoc is String && rawDoc.isNotEmpty) {
          docId = rawDoc;
        }
        if (docId == null && e['documentId'] != null) {
          docId = e['documentId']?.toString();
        }
        final rawType = e['leaveType'] as String?;
        final displayType = e['leaveTypeDisplay'] as String?;
        final rawStatus = e['status'] as String?;
        final staffObj = e['staff'] ?? e['employee'];
        String parsedStaffId = '';
        if (staffObj is Map) {
          parsedStaffId = staffObj['_id']?.toString() ??
              staffObj['id']?.toString() ??
              '';
        } else if (staffObj is String) {
          parsedStaffId = staffObj;
        }
        if (parsedStaffId.isEmpty && e['staffId'] != null) {
          parsedStaffId = e['staffId'].toString();
        }
        if (parsedStaffId.isEmpty && e['employeeId'] != null) {
          parsedStaffId = e['employeeId'].toString();
        }
        if (parsedStaffId.isEmpty) {
          parsedStaffId = currentUser.value?.id ?? '';
        }

        DateTime parsedCreatedAt = DateTime.now();
        final createdAtRaw = e['createdAt'] ??
            e['appliedAt'] ??
            e['submittedDate'] ??
            e['submissionDate'];
        if (createdAtRaw != null) {
          parsedCreatedAt =
              DateTime.tryParse(createdAtRaw.toString())?.toLocal() ??
                  DateTime.now();
        } else if (e['startDate'] != null) {
          parsedCreatedAt =
              DateTime.tryParse(e['startDate'].toString())?.toLocal() ??
                  DateTime.now();
        }

        return LeaveRequest(
          id: e['_id']?.toString() ?? e['id']?.toString() ?? '',
          staffId: parsedStaffId,
          fromDate: e['startDate']?.toString() ?? '',
          toDate: e['endDate']?.toString() ?? '',
          reason: e['reason']?.toString() ?? '',
          type: _mapBackendLeaveTypeToUi(
            rawType,
            displayType: displayType,
            hasDoc: resolvedDocName != null ||
                docUrl != null ||
                docId != null,
          ),
          status: _mapBackendStatusToUi(rawStatus),
          durationType: e['durationType']?.toString() ?? 'FULL_DAY',
          halfDaySession: e['halfDaySession']?.toString(),
          documentName: resolvedDocName,
          documentUrl: docUrl,
          documentId: docId,
          createdAt: parsedCreatedAt,
        );
      }).whereType<LeaveRequest>().toList();
    } catch (e) {
      debugPrint('fetchStaffLeaves error: $e');
    }
  }

  @override
  Future<void> requestLeave(
      {required String staffId,
      required String fromDate,
      required String toDate,
      required String reason,
      String type = 'Casual Leave',
      String durationType = 'FULL_DAY',
      String? halfDaySession,
      String? documentName,
      String? documentUrl,
      Uint8List? documentBytes}) async {
    if (reason.trim().isEmpty) {
      throw Exception('Please enter a reason for leave.');
    }

    try {
      final backendLeaveType = _mapLeaveTypeToBackend(type);
      final start = _formatDateForBackend(fromDate);
      final end = _formatDateForBackend(toDate);

      if (documentBytes != null && documentBytes.isNotEmpty) {
        final fields = <String, dynamic>{
          'leaveType': backendLeaveType,
          'startDate': start,
          'endDate': end,
          'reason': reason.trim(),
          'durationType': durationType,
          'halfDaySession': halfDaySession,
        };
        if (documentName != null && documentName.isNotEmpty) {
          fields['documentName'] = documentName;
        }
        final response = await _api.postMultipart(
          ApiConfig.leaves,
          fields: fields,
          fileFieldName: 'file',
          fileBytes: documentBytes,
          fileName: documentName ??
              (backendLeaveType == 'SICK'
                  ? 'medical_proof.pdf'
                  : 'medical_certificate.pdf'),
        );
        if (response['success'] == true) {
          await fetchStaffLeaves();
        }
      } else {
        final body = <String, dynamic>{
          'leaveType': backendLeaveType,
          'startDate': start,
          'endDate': end,
          'reason': reason.trim(),
          'durationType': durationType,
          'halfDaySession': halfDaySession,
        };
        if (documentName != null) body['documentName'] = documentName;
        if (documentUrl != null) body['documentUrl'] = documentUrl;

        final response = await _api.post(ApiConfig.leaves, body: body);
        if (response['success'] == true) {
          await fetchStaffLeaves();
        }
      }
    } catch (e) {
      debugPrint('requestLeave error: $e');
      rethrow;
    }
  }

  @override
  Future<Uint8List> downloadDocument(String documentUrlOrId) async {
    String endpoint;
    final trimmed = documentUrlOrId.trim();
    if (trimmed.startsWith('/') ||
        trimmed.startsWith('http://') ||
        trimmed.startsWith('https://')) {
      endpoint = trimmed;
    } else {
      endpoint = ApiConfig.staffDocumentDownload(trimmed);
    }
    return await _api.getBytes(endpoint);
  }

  @override
  Future<void> deleteLeaveRequest(String requestId) async {
    try {
      final response = await _api.delete(ApiConfig.leaveById(requestId));
      if (response is Map && response['success'] == true) {
        await fetchStaffLeaves();
      } else {
        throw ApiException(
          statusCode: 400,
          message: response is Map && response['message'] != null
              ? response['message'].toString()
              : 'Failed to cancel leave request.',
        );
      }
    } catch (e) {
      debugPrint('deleteLeaveRequest error: $e');
      rethrow;
    }
  }

  @override
  Future<void> reviewLeave(String requestId, bool approved) async {
    final request =
        leaveRequests.value.where((r) => r.id == requestId).firstOrNull;
    leaveRequests.value = leaveRequests.value
        .map((r) => r.id == requestId
            ? r.copyWith(
                status: approved ? LeaveStatus.approved : LeaveStatus.rejected)
            : r)
        .toList();
    if (approved &&
        request != null &&
        request.fromDate == DateTimeUtils.getTodayIsoDate()) {
      staffList.value = staffList.value
          .map((s) =>
              s.id == request.staffId ? s.copyWith(onLeaveToday: true) : s)
          .toList();
    }
  }

  @override
  Future<void> requestResignation(
      {required String staffId,
      required String lastWorkingDate,
      required String reason}) async {
    if (reason.trim().isEmpty)
      throw Exception('Please enter a resignation reason.');
    resignationRequests.value = [
      ResignationRequest(
          id: 'res_${DateTime.now().millisecondsSinceEpoch}',
          staffId: staffId,
          lastWorkingDate: lastWorkingDate,
          reason: reason.trim()),
      ...resignationRequests.value
    ];
  }

  @override
  Future<void> reviewResignation(String requestId, bool approved) async {
    final request =
        resignationRequests.value.where((r) => r.id == requestId).firstOrNull;
    resignationRequests.value = resignationRequests.value
        .map((r) => r.id == requestId
            ? r.copyWith(
                status: approved ? LeaveStatus.approved : LeaveStatus.rejected)
            : r)
        .toList();
    if (approved && request != null)
      await markStaffResigned(request.staffId, request.lastWorkingDate);
  }

  // ── Tasks ─────────────────────────────────────────────────────────────────

  @override
  Future<TaskItem> assignTask({
    required String staffId,
    required String department,
    required String description,
    required String dueDate,
  }) async {
    if (description.trim().isEmpty) {
      throw Exception('Task description cannot be empty.');
    }

    final task = TaskItem(
      id: 'task_${DateTime.now().millisecondsSinceEpoch.toRadixString(16)}',
      staffId: staffId,
      department: department,
      description: description.trim(),
      status: TaskStatus.pending,
      date: DateTimeUtils.getTodayIsoDate(),
      dueDate: dueDate.isNotEmpty ? dueDate : DateTimeUtils.getTodayIsoDate(),
    );

    tasksList.value = [task, ...tasksList.value];
    return task;
  }

  @override
  Future<void> updateTaskStatus(String taskId, String status) async {
    tasksList.value = tasksList.value.map((t) {
      if (t.id == taskId) return t.copyWith(status: status);
      return t;
    }).toList();
  }

  // ── Daily Updates ─────────────────────────────────────────────────────────

  @override
  Future<void> fetchDailyUpdates() async {
    try {
      final response = await _api.get(ApiConfig.dailyUpdates);
      if (response is Map && response['success'] == false) {
        throw FormatException(
            response['message']?.toString() ?? 'Failed to load daily updates.');
      }
      final raw = response is Map ? response['data'] : response;
      if (raw is! List) {
        throw const FormatException('Malformed daily updates response.');
      }
      dailyUpdatesList.value = raw.map((item) {
        if (item is! Map) {
          throw const FormatException('Malformed daily update item.');
        }
        return DailyUpdate.fromJson(Map<String, dynamic>.from(item));
      }).toList();
    } on ApiException catch (e) {
      debugPrint('fetchDailyUpdates error: $e');
      rethrow;
    } catch (e) {
      debugPrint('fetchDailyUpdates unexpected error: $e');
      rethrow;
    }
  }

  @override
  Future<List<BirthdayEmployee>> fetchTodaysBirthdays() async {
    final response = await _api.get(ApiConfig.birthdaysToday);
    final decoded = response is String ? jsonDecode(response) : response;
    if (decoded is Map && decoded['success'] == false) {
      throw FormatException(
          decoded['message']?.toString() ?? 'Failed to load birthdays.');
    }
    final data = decoded is Map ? decoded['data'] : decoded;
    final raw = data is Map
        ? data['birthdays']
        : data is List
            ? data
            : decoded is Map
                ? (decoded['birthdays'] ?? decoded['employees'])
                : data;
    if (raw == null) {
      if (decoded is Map && decoded['data'] == null) return const [];
      throw const FormatException('Malformed birthdays response.');
    }
    if (raw is! List) {
      throw const FormatException('Malformed birthdays response.');
    }
    return raw.map((item) {
      if (item is! Map) {
        throw const FormatException('Malformed birthday employee.');
      }
      return BirthdayEmployee.fromJson(Map<String, dynamic>.from(item));
    }).toList();
  }

  @override
  Future<DailyUpdate> submitDailyUpdate(
    String title,
    String text,
  ) async {
    final trimmedTitle = title.trim();
    final trimmedText = text.trim();
    if (trimmedTitle.isEmpty) {
      throw Exception('Please enter a title for the update.');
    }
    if (trimmedText.isEmpty) {
      throw Exception('Please enter details for the update.');
    }

    try {
      final response = await _api.post(
        ApiConfig.dailyUpdates,
        body: {
          'title': trimmedTitle,
          'updateText': trimmedText,
        },
      );

      if (response is Map && response['success'] == false) {
        throw Exception(response['message']?.toString() ??
            'Failed to submit daily update.');
      }

      final rawData = response is Map && response.containsKey('data')
          ? response['data']
          : response;
      if (rawData is! Map) {
        throw const FormatException('Malformed daily update response.');
      }

      final update = DailyUpdate.fromJson(Map<String, dynamic>.from(rawData));
      if (update.id.isEmpty ||
          update.title.isEmpty ||
          update.updateText.isEmpty) {
        throw const FormatException(
            'Daily update response is missing persisted update fields.');
      }
      dailyUpdatesList.value = [update, ...dailyUpdatesList.value];
      return update;
    } on ApiException catch (e) {
      debugPrint('submitDailyUpdate ApiException: $e');
      rethrow;
    } catch (e) {
      debugPrint('submitDailyUpdate error: $e');
      if (e is Exception) rethrow;
      throw Exception(e.toString());
    }
  }

  @override
  Future<DailyUpdate> updateDailyUpdate(
    String id,
    String title,
    String text,
  ) async {
    final trimmedTitle = title.trim();
    final trimmedText = text.trim();
    if (id.trim().isEmpty) {
      throw Exception('Cannot edit an update that has not been saved yet.');
    }
    if (trimmedTitle.isEmpty) {
      throw Exception('Please enter a title for the update.');
    }
    if (trimmedText.isEmpty) {
      throw Exception('Please enter details for the update.');
    }

    try {
      final response = await _api.put(
        ApiConfig.dailyUpdateById(id.trim()),
        body: {
          'title': trimmedTitle,
          'updateText': trimmedText,
        },
      );

      if (response is Map && response['success'] == false) {
        throw Exception(response['message']?.toString() ??
            'Failed to save daily update.');
      }

      final rawData = response is Map && response.containsKey('data')
          ? response['data']
          : response;
      if (rawData is! Map) {
        throw const FormatException('Malformed daily update response.');
      }

      final update = DailyUpdate.fromJson(Map<String, dynamic>.from(rawData));
      // Replace the edited item in place (no duplicate entry).
      final current = dailyUpdatesList.value;
      final index = current.indexWhere((u) => u.id == update.id);
      dailyUpdatesList.value = index == -1
          ? [update, ...current]
          : [...current]..[index] = update;
      return update;
    } on ApiException catch (e) {
      debugPrint('updateDailyUpdate ApiException: $e');
      rethrow;
    } catch (e) {
      debugPrint('updateDailyUpdate error: $e');
      if (e is Exception) rethrow;
      throw Exception(e.toString());
    }
  }

  // ── Daily update review & HR feedback ───────────────────────────────────

  dynamic _dataOf(dynamic response, String fallbackError) {
    if (response is Map && response['success'] == false) {
      throw Exception(response['message']?.toString() ?? fallbackError);
    }
    return response is Map && response.containsKey('data')
        ? response['data']
        : response;
  }

  @override
  Future<List<DailyUpdate>> fetchMyDailyUpdates({String? reviewStatus}) async {
    final response = await _api.get(
      ApiConfig.dailyUpdates,
      queryParams: {
        'limit': 100,
        if (reviewStatus != null && reviewStatus.isNotEmpty)
          'reviewStatus': reviewStatus,
      },
    );
    final raw = _dataOf(response, 'Failed to load daily updates.');
    if (raw is! List) {
      throw const FormatException('Malformed daily updates response.');
    }
    return raw
        .whereType<Map>()
        .map((e) => DailyUpdate.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  @override
  Future<DailyUpdate> fetchDailyUpdate(String id) async {
    final raw = _dataOf(await _api.get(ApiConfig.dailyUpdateById(id)),
        'Failed to load the daily update.');
    if (raw is! Map) {
      throw const FormatException('Malformed daily update response.');
    }
    return DailyUpdate.fromJson(Map<String, dynamic>.from(raw));
  }

  @override
  Future<List<DailyUpdateComment>> fetchDailyUpdateComments(String id) async {
    final raw = _dataOf(await _api.get(ApiConfig.dailyUpdateComments(id)),
        'Failed to load comments.');
    if (raw is! List) {
      throw const FormatException('Malformed comments response.');
    }
    return raw
        .whereType<Map>()
        .map((e) => DailyUpdateComment.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  DailyUpdateComment _commentFrom(dynamic response, String fallbackError) {
    final raw = _dataOf(response, fallbackError);
    if (raw is! Map) {
      throw const FormatException('Malformed comment response.');
    }
    return DailyUpdateComment.fromJson(Map<String, dynamic>.from(raw));
  }

  String _requireText(String text) {
    final t = text.trim();
    if (t.isEmpty) throw Exception('Please type a reply first.');
    return t;
  }

  @override
  Future<DailyUpdateComment> replyToDailyUpdate(String id, String text,
      {String? parentId}) async {
    final body = <String, dynamic>{
      'text': _requireText(text),
      if (parentId != null && parentId.isNotEmpty) 'parentId': parentId,
    };
    return _commentFrom(
        await _api.post(ApiConfig.dailyUpdateComments(id), body: body),
        'Failed to send reply.');
  }

  @override
  Future<DailyUpdateComment> editDailyUpdateReply(
      String id, String commentId, String text) async {
    return _commentFrom(
        await _api.put(ApiConfig.dailyUpdateComment(id, commentId),
            body: {'text': _requireText(text)}),
        'Failed to update reply.');
  }

  @override
  Future<void> deleteDailyUpdateReply(String id, String commentId) async {
    _dataOf(await _api.delete(ApiConfig.dailyUpdateComment(id, commentId)),
        'Failed to delete reply.');
  }

  @override
  Future<void> markDailyUpdateFeedbackSeen(String id) async {
    _dataOf(await _api.post(ApiConfig.dailyUpdateFeedbackSeen(id)),
        'Failed to mark feedback as seen.');
    // Keep the home card badge in sync without another request.
    final current = dailyUpdatesList.value;
    final index = current.indexWhere((u) => u.id == id);
    if (index != -1 && current[index].unreadFeedbackCount != 0) {
      dailyUpdatesList.value = [...current]
        ..[index] = current[index].copyWith(unreadFeedbackCount: 0);
    }
  }

  @override
  Future<int> fetchDailyUpdateUnreadCount() async {
    final raw = _dataOf(
      await _api.get(ApiConfig.dailyUpdateUnreadCount),
      'Failed to load unread feedback count.',
    );
    // The backend returns { unreadFeedbackCount: n } inside its standard
    // success/data envelope (not unreadCount).
    final value = raw is Map ? raw['unreadFeedbackCount'] : raw;
    if (value is int && value >= 0) return value;
    if (value is num && value >= 0 && value == value.roundToDouble()) {
      return value.toInt();
    }
    throw const FormatException('Malformed unread feedback count response.');
  }

  @override
  Future<DailyUpdateSummary> fetchDailyUpdateSummary() async {
    final raw = _dataOf(await _api.get(ApiConfig.dailyUpdateSummary),
        'Failed to load summary.');
    if (raw is! Map) {
      throw const FormatException('Malformed summary response.');
    }
    return DailyUpdateSummary.fromJson(Map<String, dynamic>.from(raw));
  }

  @override
  Future<List<StaffChatMessage>> fetchDepartmentMessages({
    String? departmentKey,
    int page = 1,
    int limit = 50,
  }) async {
    try {
      final key = _requireDepartmentKey(departmentKey);
      final endpoint = ApiConfig.staffDepartmentMessages(key);
      final response = await _api.get(
        endpoint,
        queryParams: {'page': page, 'limit': limit},
      );

      dynamic rawData = response;
      if (response is Map<String, dynamic> && response.containsKey('data')) {
        rawData = response['data'];
      }

      final List<StaffChatMessage> messages = [];
      if (rawData is List) {
        for (final item in rawData) {
          if (item is Map) {
            final message =
                StaffChatMessage.fromJson(Map<String, dynamic>.from(item));
            if (message.conversationType == 'DEPARTMENT' &&
                canonicalDepartmentKey(message.departmentKey) == key) {
              messages.add(message);
            }
          }
        }
      }

      // Sort chronological (oldest to newest)
      messages.sort((a, b) => a.timestamp.compareTo(b.timestamp));

      // Reconcile with existing messages to avoid dropping in-flight socket messages
      final existingMap = {
        for (final m in departmentChatMessages.value)
          if (m.id.isNotEmpty &&
              m.conversationType == 'DEPARTMENT' &&
              canonicalDepartmentKey(m.departmentKey) == key)
            m.id: m
      };
      for (final m in messages) {
        if (m.id.isNotEmpty) {
          existingMap[m.id] = m;
        }
      }
      final merged = existingMap.values.toList()
        ..sort((a, b) => a.timestamp.compareTo(b.timestamp));

      departmentChatMessages.value = merged;
      return merged;
    } on ApiException catch (e) {
      debugPrint('fetchDepartmentMessages ApiException: $e');
      rethrow;
    } catch (e) {
      debugPrint('fetchDepartmentMessages error: $e');
      if (e is Exception) rethrow;
      throw Exception(e.toString());
    }
  }

  @override
  Future<int> fetchDepartmentChatUnreadCount({String? departmentKey}) async {
    final key = _requireDepartmentKey(departmentKey);
    final response = await _api.get(
      ApiConfig.staffDepartmentUnreadMessageCount(key),
    );
    final data = response is Map ? response['data'] : null;
    final value = data is Map ? data['unreadCount'] : null;
    if (value is int && value >= 0) return value;
    if (value is num && value >= 0) return value.toInt();
    if (value is String) {
      final parsed = int.tryParse(value);
      if (parsed != null && parsed >= 0) return parsed;
    }
    throw const FormatException('Malformed department chat unread count.');
  }

  @override
  Future<void> markDepartmentMessagesRead(List<String> messageIds,
      {String? departmentKey}) async {
    final key = _requireDepartmentKey(departmentKey);
    final ids = messageIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();
    if (ids.isEmpty) return;

    final response = await _api.post(
      ApiConfig.staffDepartmentMessagesRead(key),
      body: {'messageIds': ids},
    );
    final data = response is Map ? response['data'] : null;
    if ((response is Map && response['success'] == false) ||
        data is! Map ||
        data['markedRead'] is! num ||
        data['unreadCount'] is! num) {
      throw const FormatException(
          'Malformed mark chat messages read response.');
    }
  }

  @override
  Future<StaffChatSearchPage> searchDepartmentMessages({
    required String departmentKey,
    required String query,
    int page = 1,
    int limit = 30,
  }) async {
    final key = _requireDepartmentKey(departmentKey);
    final response = await _api.get(
      ApiConfig.staffDepartmentMessageSearch(key),
      queryParams: {'q': query, 'page': page, 'limit': limit},
    );
    final data = response is Map ? response['data'] : response;
    final messages = data is List
        ? data
            .whereType<Map>()
            .map((item) =>
                StaffChatMessage.fromJson(Map<String, dynamic>.from(item)))
            .where((message) =>
                message.conversationType == 'DEPARTMENT' &&
                canonicalDepartmentKey(message.departmentKey) == key)
            .toList()
        : <StaffChatMessage>[];
    messages.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    final pagination = response is Map && response['pagination'] is Map
        ? Map<String, dynamic>.from(response['pagination'] as Map)
        : const <String, dynamic>{};
    return StaffChatSearchPage(
      messages: messages,
      hasMore: pagination['hasMore'] == true,
    );
  }

  @override
  Future<void> clearDepartmentMessages({required String departmentKey}) async {
    final key = _requireDepartmentKey(departmentKey);
    await _api.post(ApiConfig.staffDepartmentChatClear(key));
    departmentChatMessages.value = [];
  }

  @override
  Future<StaffChatMessage> sendDepartmentMessage(
    String text, {
    String? departmentKey,
    String? clientMessageId,
  }) async {
    final trimmedText = text.trim();
    if (trimmedText.isEmpty) {
      throw Exception('Message cannot be empty');
    }

    final key = _requireDepartmentKey(departmentKey);

    final effectiveClientMessageId =
        clientMessageId ?? 'client_${DateTime.now().millisecondsSinceEpoch}';

    try {
      final endpoint = ApiConfig.staffDepartmentMessages(key);

      final body = <String, dynamic>{
        'text': trimmedText,
        'clientMessageId': effectiveClientMessageId,
      };

      final response = await _api.post(endpoint, body: body);

      dynamic rawData = response;
      if (response is Map<String, dynamic> && response.containsKey('data')) {
        rawData = response['data'];
      }

      if (rawData is! Map) {
        throw Exception('Invalid message response received from backend');
      }

      final savedMessage = StaffChatMessage.fromJson(
        Map<String, dynamic>.from(rawData),
      );
      if (savedMessage.conversationType != 'DEPARTMENT' ||
          canonicalDepartmentKey(savedMessage.departmentKey) != key) {
        throw const FormatException(
            'Message response is missing valid department metadata.');
      }

      // Reconcile local departmentChatMessages
      final currentList =
          List<StaffChatMessage>.from(departmentChatMessages.value);
      final existingIndex = currentList.indexWhere((m) =>
          (m.id.isNotEmpty && m.id == savedMessage.id) ||
          (m.clientMessageId != null &&
              m.clientMessageId == savedMessage.clientMessageId));

      if (existingIndex >= 0) {
        currentList[existingIndex] = savedMessage;
      } else {
        currentList.add(savedMessage);
      }
      currentList.sort((a, b) => a.timestamp.compareTo(b.timestamp));
      departmentChatMessages.value = currentList;

      return savedMessage;
    } on ApiException catch (e) {
      debugPrint('sendDepartmentMessage ApiException: $e');
      rethrow;
    } catch (e) {
      debugPrint('sendDepartmentMessage error: $e');
      if (e is Exception) rethrow;
      throw Exception(e.toString());
    }
  }

  @override
  Future<void> deleteDepartmentMessageForMe(String messageId,
      {required String departmentKey}) async {
    try {
      await _api.patch(ApiConfig.staffDepartmentMessageDeleteForMe(
          _requireDepartmentKey(departmentKey), messageId));
      departmentChatMessages.value =
          departmentChatMessages.value.where((m) => m.id != messageId).toList();
    } catch (e) {
      debugPrint('deleteDepartmentMessageForMe error: $e');
      rethrow;
    }
  }

  @override
  Future<void> deleteDepartmentMessageForEveryone(String messageId,
      {required String departmentKey}) async {
    try {
      await _api.delete(ApiConfig.staffDepartmentMessageDelete(
          _requireDepartmentKey(departmentKey), messageId));
      departmentChatMessages.value = departmentChatMessages.value
          .map((message) => message.id == messageId
              ? message.copyWith(deletedForEveryone: true, text: '')
              : message)
          .toList();
    } catch (e) {
      debugPrint('deleteDepartmentMessageForEveryone error: $e');
      rethrow;
    }
  }

  void dispose() {
    currentUser.dispose();
    staffList.dispose();
    attendanceList.dispose();
    staffSignInRecords.dispose();
    tasksList.dispose();
    dailyUpdatesList.dispose();
    leaveRequests.dispose();
    resignationRequests.dispose();
    isFirebaseConnected.dispose();
    departmentChatMessages.dispose();
  }
}
