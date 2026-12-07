import 'package:flutter/foundation.dart';
import 'package:hr_core/models.dart';
import 'package:hr_core/hr_repository.dart';
import 'package:hr_core/core/api/api_exception.dart';

class MockHRRepository implements HRRepository {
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
  final isFirebaseConnected = ValueNotifier<bool>(true);
  @override
  final departmentChatMessages = ValueNotifier<List<StaffChatMessage>>([
    StaffChatMessage(
      id: 'mock_chat_1',
      senderId: 'staff_anshi',
      senderName: 'Anshi M.',
      senderRole: 'STAFF',
      departmentKey: 'tech',
      conversationType: 'DEPARTMENT',
      text:
          'Good morning team 👋 Hope everyone has a smooth and productive Wednesday.',
      timestamp: DateTime(2026, 9, 24, 9, 12),
      isRead: true,
    ),
    StaffChatMessage(
      id: 'mock_chat_2',
      senderId: 'staff_rahul',
      senderName: 'Rahul K.',
      senderRole: 'STAFF',
      departmentKey: 'tech',
      conversationType: 'DEPARTMENT',
      text: 'Good morning! 🚀 Starting the client installation at Apex Tower.',
      timestamp: DateTime(2026, 9, 24, 9, 18),
      isRead: true,
    ),
    StaffChatMessage(
      id: 'mock_chat_3',
      senderId: 'staff_priya',
      senderName: 'Priya S.',
      senderRole: 'STAFF',
      departmentKey: 'tech',
      conversationType: 'DEPARTMENT',
      text:
          'Wishing you all a great Wednesday. Don’t forget to sync your updates before EOD.',
      timestamp: DateTime(2026, 9, 24, 9, 26),
      isRead: true,
    ),
    StaffChatMessage(
      id: 'mock_chat_4',
      senderId: 'staff_anshi',
      senderName: 'Anshi M.',
      senderRole: 'STAFF',
      departmentKey: 'tech',
      conversationType: 'DEPARTMENT',
      text:
          'Friendly reminder: Please submit your daily work updates before 6 PM today. ✅',
      timestamp: DateTime(2026, 9, 24, 10, 2),
      isRead: true,
    ),
    StaffChatMessage(
      id: 'mock_chat_5',
      senderId: 'hr_admin',
      senderName: 'HR Team',
      senderRole: 'HR',
      departmentKey: 'tech',
      conversationType: 'DEPARTMENT',
      text:
          'Office will start at 9:30 AM tomorrow for scheduled infrastructure maintenance.',
      timestamp: DateTime(2026, 9, 24, 11, 15),
      isRead: true,
    ),
  ]);
  final List<Map<String, dynamic>> departmentMessagesReadRequests = [];

  @override
  Future<Staff> signIn(String email, String password,
      {String workMode = 'OFFICE', String? department}) async {
    return Staff(
        id: '1',
        name: 'Mock',
        email: email,
        department: department ?? 'Tech',
        role: Role.staff,
        status: Status.active);
  }

  @override
  Future<void> recordStaffSignIn(StaffSignInRecord record) async {}

  @override
  Future<void> switchUserDirect(Staff staff) async {}

  @override
  void signOut() {
    currentUser.value = null;
  }

  @override
  Future<String> sendPasswordReset(String email) async => 'Sent';

  @override
  Future<Staff> addStaff(
      {required String name,
      required String email,
      required String phoneNumber,
      required String department,
      required String role,
      required String joinDate}) async {
    throw UnimplementedError();
  }

  @override
  Future<void> updateStaff(Staff staff) async {}

  @override
  Future<void> markStaffResigned(String staffId, String resignedDate) async {}

  @override
  Future<Staff> fetchProfile() async {
    return Staff(
        id: '1',
        name: 'Mock',
        email: 'mock@example.com',
        department: 'Tech',
        role: Role.staff,
        status: Status.active);
  }

  @override
  Future<void> updateProfile({String? phone, String? address}) async {}

  @override
  Future<void> fetchStaffAttendance() async {}

  @override
  Future<Attendance> fetchAttendanceDetail(String attendanceId) async {
    for (final a in attendanceList.value) {
      if (a.id == attendanceId) return a;
    }
    return Attendance(
      id: attendanceId,
      date: '2026-11-06',
      checkInTime: '09:30 AM',
      checkOutTime: '06:00 PM',
      status: 'PRESENT',
      workMode: 'Office',
      department: 'Tech',
    );
  }

  @override
  Future<void> clearAttendanceHistory() async {
    final active = attendanceList.value.where((a) => a.isOngoing).toList();
    attendanceList.value = active;
  }

  @override
  Future<Attendance> checkIn(String staffId) async {
    final att = Attendance(
        id: 'att1',
        staffId: staffId,
        date: DateTime.now().toIso8601String(),
        checkInTime: DateTime.now().toIso8601String(),
        breaks: []);
    attendanceList.value = [att, ...attendanceList.value];
    return att;
  }

  @override
  Future<void> checkOut(String attendanceId) async {
    final idx = attendanceList.value.indexWhere((a) => a.id == attendanceId);
    if (idx != -1) {
      final a = attendanceList.value[idx];
      attendanceList.value[idx] =
          a.copyWith(checkOutTime: DateTime.now().toIso8601String());
      attendanceList.value = List.from(attendanceList.value);
    }
  }

  @override
  Future<void> toggleBreak(String attendanceId, {String? breakType}) async {
    final idx = attendanceList.value.indexWhere((a) => a.id == attendanceId);
    if (idx != -1) {
      final a = attendanceList.value[idx];
      if (a.isOnBreak) {
        final b = a.breaks.last;
        final updatedBreaks = List<AttendanceBreak>.from(a.breaks);
        const duration = 15 * 60;
        updatedBreaks.last = AttendanceBreak(
          id: b.id,
          attendanceId: b.attendanceId,
          breakType: b.breakType,
          startTime: b.startTime,
          endTime: DateTime.now(),
          durationSeconds: duration,
        );
        attendanceList.value[idx] = a.copyWith(
          breaks: updatedBreaks,
          clearBreakStartedAt: true,
          totalBreakSeconds: a.totalBreakSeconds + duration,
        );
      } else {
        final type = breakType ?? 'lunch';
        final b = AttendanceBreak(
          id: 'b1',
          attendanceId: attendanceId,
          breakType: type,
          startTime: DateTime.now(),
        );
        attendanceList.value[idx] = a.copyWith(
          breaks: [...a.breaks, b],
          breakStartedAt: DateTime.now(),
        );
      }
      attendanceList.value = List.from(attendanceList.value);
    }
  }

  @override
  Future<void> requestLeave({
    required String staffId,
    required String fromDate,
    required String toDate,
    required String reason,
    String type = 'Casual Leave',
    String durationType = 'FULL_DAY',
    String? halfDaySession,
    String? documentName,
    String? documentUrl,
    Uint8List? documentBytes,
  }) async {
    leaveRequests.value = [
      LeaveRequest(
        id: 'l1',
        staffId: staffId,
        fromDate: fromDate,
        toDate: toDate,
        reason: reason,
        type: type,
        documentName: documentName,
        documentUrl: documentUrl,
        createdAt: DateTime.now(),
      ),
      ...leaveRequests.value
    ];
  }

  @override
  Future<Uint8List> downloadDocument(String documentUrlOrId) async {
    return Uint8List(0);
  }

  @override
  Future<void> reviewLeave(String requestId, bool approved) async {
    leaveRequests.value = leaveRequests.value
        .map((r) => r.id == requestId
            ? r.copyWith(
                status: approved ? LeaveStatus.approved : LeaveStatus.rejected)
            : r)
        .toList();
  }

  @override
  Future<void> fetchStaffLeaves() async {}

  @override
  Future<void> deleteLeaveRequest(String requestId) async {
    final target =
        leaveRequests.value.where((l) => l.id == requestId).firstOrNull;
    if (target != null && target.status.toLowerCase() != 'pending') {
      throw ApiException(
        statusCode: 400,
        message: 'Cannot cancel leave request that is already ${target.status}',
      );
    }
    leaveRequests.value =
        leaveRequests.value.where((l) => l.id != requestId).toList();
  }

  @override
  Future<void> requestResignation(
      {required String staffId,
      required String lastWorkingDate,
      required String reason}) async {}

  @override
  Future<void> reviewResignation(String requestId, bool approved) async {}

  @override
  Future<TaskItem> assignTask(
      {required String staffId,
      required String department,
      required String description,
      required String dueDate}) async {
    throw UnimplementedError();
  }

  @override
  Future<void> updateTaskStatus(String taskId, String status) async {}

  @override
  Future<void> fetchDailyUpdates() async {
    // Mock: no-op; tests set dailyUpdatesList.value directly
  }

  @override
  Future<List<BirthdayEmployee>> fetchTodaysBirthdays() async => const [];

  @override
  Future<DailyUpdate> submitDailyUpdate(String title, String text) async {
    if (title.trim().isEmpty)
      throw Exception('Please enter a title for the update.');
    if (text.trim().isEmpty)
      throw Exception('Please enter details for the update.');
    final update = DailyUpdate(
      id: 'mock_upd_${DateTime.now().millisecondsSinceEpoch}',
      staffId: currentUser.value?.id ?? '',
      title: title.trim(),
      updateText: text.trim(),
      date: DateTime.now().toIso8601String().substring(0, 10),
      createdAt: DateTime.now(),
    );
    dailyUpdatesList.value = [update, ...dailyUpdatesList.value];
    return update;
  }

  // ── Daily update review & HR feedback (in-memory) ──
  /// Comments per update id; tests can seed HR comments here.
  final Map<String, List<DailyUpdateComment>> mockComments = {};
  final Set<String> seenUpdateIds = {};
  int _commentSeq = 0;

  DailyUpdate _withFeedback(DailyUpdate u) {
    final list = mockComments[u.id] ?? const <DailyUpdateComment>[];
    final active = list.where((c) => !c.isDeleted).toList();
    final hasHr = active.any((c) => c.isFromHR);
    return u.copyWith(
      comments: list,
      commentCount: active.length,
      canReply: hasHr,
      reviewStatus: hasHr ? 'REVIEWED' : u.reviewStatus,
      unreadFeedbackCount: seenUpdateIds.contains(u.id)
          ? 0
          : active.where((c) => c.isFromHR).length,
    );
  }

  @override
  Future<List<DailyUpdate>> fetchMyDailyUpdates({String? reviewStatus}) async {
    final all = dailyUpdatesList.value.map(_withFeedback).toList();
    if (reviewStatus == null || reviewStatus.isEmpty) return all;
    return all.where((u) => u.reviewStatus == reviewStatus).toList();
  }

  @override
  Future<DailyUpdate> fetchDailyUpdate(String id) async {
    final u = dailyUpdatesList.value.firstWhere((u) => u.id == id,
        orElse: () => throw Exception('Daily update not found'));
    return _withFeedback(u);
  }

  @override
  Future<List<DailyUpdateComment>> fetchDailyUpdateComments(String id) async =>
      List.of(mockComments[id] ?? const <DailyUpdateComment>[]);

  @override
  Future<DailyUpdateComment> replyToDailyUpdate(String id, String text,
      {String? parentId}) async {
    final list = mockComments.putIfAbsent(id, () => []);
    if (!list.any((c) => c.isFromHR && !c.isDeleted)) {
      throw Exception(
          'You can reply only after HR has commented on this update.');
    }
    if (text.trim().isEmpty) throw Exception('Please type a reply first.');
    final c = DailyUpdateComment(
      id: 'mock_c_${++_commentSeq}',
      parentId: parentId,
      text: text.trim(),
      authorId: currentUser.value?.id ?? 'staff_test',
      authorName: currentUser.value?.name ?? 'Test Staff',
      authorRole: 'STAFF',
      createdAt: DateTime.now(),
    );
    list.add(c);
    return c;
  }

  @override
  Future<DailyUpdateComment> editDailyUpdateReply(
      String id, String commentId, String text) async {
    final list = mockComments[id] ?? [];
    final i = list.indexWhere((c) => c.id == commentId);
    if (i == -1) throw Exception('Comment not found');
    final old = list[i];
    final updated = DailyUpdateComment(
      id: old.id,
      parentId: old.parentId,
      text: text.trim(),
      authorId: old.authorId,
      authorName: old.authorName,
      authorRole: old.authorRole,
      isEdited: true,
      createdAt: old.createdAt,
    );
    list[i] = updated;
    return updated;
  }

  @override
  Future<void> deleteDailyUpdateReply(String id, String commentId) async {
    final list = mockComments[id];
    final index = list?.indexWhere((c) => c.id == commentId) ?? -1;
    if (index < 0) return;
    final old = list![index];
    final authorId = old.authorId.trim().toLowerCase();
    final authUserId = currentUser.value?.authUserId?.trim().toLowerCase();
    if (old.isFromHR ||
        (authUserId?.isNotEmpty != true || authorId != authUserId)) {
      throw Exception('Forbidden');
    }
    list[index] = DailyUpdateComment(
      id: old.id,
      parentId: old.parentId,
      text: 'This message was deleted',
      authorId: old.authorId,
      authorName: old.authorName,
      authorRole: old.authorRole,
      isEdited: old.isEdited,
      isDeleted: true,
      createdAt: old.createdAt,
    );
  }

  @override
  Future<void> markDailyUpdateFeedbackSeen(String id) async {
    seenUpdateIds.add(id);
    final current = dailyUpdatesList.value;
    final i = current.indexWhere((u) => u.id == id);
    if (i != -1) {
      dailyUpdatesList.value = [...current]..[i] =
          current[i].copyWith(unreadFeedbackCount: 0);
    }
  }

  @override
  Future<int> fetchDailyUpdateUnreadCount() async {
    final updates = dailyUpdatesList.value.map(_withFeedback);
    return updates.fold<int>(
        0, (total, update) => total + update.unreadFeedbackCount);
  }

  @override
  Future<DailyUpdateSummary> fetchDailyUpdateSummary() async {
    final all = dailyUpdatesList.value.map(_withFeedback).toList();
    final unread = all.fold<int>(0, (n, u) => n + u.unreadFeedbackCount);
    return DailyUpdateSummary(
      totalUpdates: all.length,
      pending: all.where((u) => !u.isReviewed).length,
      reviewed: all.where((u) => u.isReviewed).length,
      newFeedback: unread,
      updatesWithUnreadFeedback:
          all.where((u) => u.unreadFeedbackCount > 0).length,
    );
  }

  @override
  Future<DailyUpdate> updateDailyUpdate(
      String id, String title, String text) async {
    if (title.trim().isEmpty) {
      throw Exception('Please enter a title for the update.');
    }
    if (text.trim().isEmpty) {
      throw Exception('Please enter details for the update.');
    }
    final current = dailyUpdatesList.value;
    final index = current.indexWhere((u) => u.id == id);
    if (index == -1) throw Exception('Daily update not found');
    final updated =
        current[index].copyWith(title: title.trim(), updateText: text.trim());
    dailyUpdatesList.value = [...current]..[index] = updated;
    return updated;
  }

  @override
  Future<List<StaffChatMessage>> fetchDepartmentMessages({
    String? departmentKey,
    int page = 1,
    int limit = 50,
  }) async {
    return departmentChatMessages.value;
  }

  @override
  Future<int> fetchDepartmentChatUnreadCount({String? departmentKey}) async {
    final key = canonicalDepartmentKey(
        departmentKey ?? currentUser.value?.department ?? '');
    return departmentChatMessages.value.where((message) {
      return message.conversationType == 'DEPARTMENT' &&
          canonicalDepartmentKey(message.departmentKey) == key &&
          message.isHR &&
          !message.isRead &&
          !message.isSentBy(currentUser.value);
    }).length;
  }

  @override
  Future<void> markDepartmentMessagesRead(
    List<String> messageIds, {
    String? departmentKey,
  }) async {
    departmentMessagesReadRequests.add({
      'departmentKey': departmentKey ?? currentUser.value?.department ?? '',
      'messageIds': List<String>.from(messageIds),
    });
    final key = canonicalDepartmentKey(
        departmentKey ?? currentUser.value?.department ?? '');
    final ids = messageIds.toSet();
    departmentChatMessages.value = departmentChatMessages.value.map((message) {
      if (ids.contains(message.id) &&
          message.conversationType == 'DEPARTMENT' &&
          canonicalDepartmentKey(message.departmentKey) == key) {
        return message.copyWith(isRead: true);
      }
      return message;
    }).toList();
  }

  @override
  Future<StaffChatSearchPage> searchDepartmentMessages({
    required String departmentKey,
    required String query,
    int page = 1,
    int limit = 30,
  }) async =>
      StaffChatSearchPage(
          messages: departmentChatMessages.value
              .where((message) =>
                  message.text.toLowerCase().contains(query.toLowerCase()))
              .toList(),
          hasMore: false);

  @override
  Future<void> clearDepartmentMessages({required String departmentKey}) async {
    departmentChatMessages.value = [];
  }

  @override
  Future<StaffChatMessage> sendDepartmentMessage(
    String text, {
    String? departmentKey,
    String? clientMessageId,
  }) async {
    final sender = currentUser.value;
    final message = StaffChatMessage(
      id: 'mock_msg_${DateTime.now().millisecondsSinceEpoch}',
      senderId: sender?.id ?? 'staff_chat_test',
      senderName:
          sender?.name.isNotEmpty == true ? sender!.name : 'Staff Member',
      senderRole: 'STAFF',
      departmentKey: departmentKey ?? sender?.department ?? '',
      conversationType: 'DEPARTMENT',
      clientMessageId: clientMessageId,
      text: text,
      timestamp: DateTime.now(),
      isRead: false,
    );
    departmentChatMessages.value = [...departmentChatMessages.value, message];
    return message;
  }

  @override
  Future<void> deleteDepartmentMessageForMe(String messageId,
      {required String departmentKey}) async {
    departmentChatMessages.value =
        departmentChatMessages.value.where((m) => m.id != messageId).toList();
  }

  @override
  Future<void> deleteDepartmentMessageForEveryone(String messageId,
      {required String departmentKey}) async {
    departmentChatMessages.value =
        departmentChatMessages.value.where((m) => m.id != messageId).toList();
  }
}
