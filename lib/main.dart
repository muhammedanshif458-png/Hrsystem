import 'package:flutter/material.dart';
import 'hr_repository.dart';
import 'login_screen.dart';
import 'models.dart';
import 'staff_department_screen.dart';
import 'staff_screens.dart';
import 'storage/token_storage.dart';
import 'services/api_service.dart';
import 'services/staff_chat_socket_service.dart';

final GlobalKey<ScaffoldMessengerState> _messengerKey =
    GlobalKey<ScaffoldMessengerState>();

void main() => runApp(const StaffHubApp());

class StaffHubApp extends StatefulWidget {
  const StaffHubApp({super.key});

  @override
  State<StaffHubApp> createState() => _StaffHubAppState();
}

class _StaffHubAppState extends State<StaffHubApp> {
  ThemeMode _themeMode = ThemeMode.light;

  @override
  void initState() {
    super.initState();
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    final saved = await TokenStorage.getThemeMode();
    if (saved != null && mounted) {
      final mode = switch (saved) {
        'dark' => ThemeMode.dark,
        'system' => ThemeMode.system,
        _ => ThemeMode.light,
      };
      setState(() {
        _themeMode = mode;
        staffHubThemeMode = mode;
      });
    }
  }

  void _onThemeChanged(ThemeMode mode) {
    setState(() {
      _themeMode = mode;
      staffHubThemeMode = mode;
    });
    TokenStorage.saveThemeMode(mode.name);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'LY Staff',
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: _messengerKey,
        themeMode: _themeMode,
        theme: staffHubThemeData(ThemeMode.light),
        darkTheme: staffHubThemeData(ThemeMode.dark),
        home: _AppPages(
          themeMode: _themeMode,
          onThemeModeChanged: _onThemeChanged,
        ),
      );
}

class _AppPages extends StatefulWidget {
  const _AppPages({required this.themeMode, required this.onThemeModeChanged});
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;

  @override
  State<_AppPages> createState() => _AppPagesState();
}

class _AppPagesState extends State<_AppPages> {
  bool _loggedIn = false;
  bool _departmentSelected = false;
  String? _selectedDepartment;
  int _page = 0;
  final HRRepositoryImpl _repository = HRRepositoryImpl();
  Staff? _staff;
  String _workMode = 'Office';
  String? _workLocation;
  bool _restoringSession = true;
  bool _logoutInProgress = false;
  bool _deactivated = false;
  Set<String> _authenticatedStaffIds = {};
  late final void Function() _removeDeactivationListener;

  @override
  void initState() {
    super.initState();
    ApiService.onAccountDeactivated = _deactivateCurrentSession;
    _removeDeactivationListener = StaffChatSocketService()
        .addAccountDeactivatedListener(_onAccountDeactivatedEvent);
    _restoreSession();
  }

  @override
  void dispose() {
    _removeDeactivationListener();
    if (ApiService.onAccountDeactivated == _deactivateCurrentSession) {
      ApiService.onAccountDeactivated = null;
    }
    super.dispose();
  }

  void _onAccountDeactivatedEvent(Map<String, dynamic> payload) {
    if (StaffChatSocketService.payloadMatchesStaff(
        payload, _authenticatedStaffIds)) {
      _deactivateCurrentSession();
    }
  }

  void _deactivateCurrentSession() {
    if (_logoutInProgress || _deactivated || !mounted) return;
    _logoutInProgress = true;
    _deactivated = true;
    StaffChatSocketService().disconnectAuthenticated();
    _repository.signOut();
    setState(() {
      _loggedIn = false;
      _departmentSelected = false;
      _selectedDepartment = null;
      _staff = null;
      _authenticatedStaffIds = {};
      _workMode = 'Office';
      _workLocation = null;
      _page = 0;
      _restoringSession = false;
    });
    _messengerKey.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(
        content: Text('Your account has been deactivated. Please contact HR.'),
      ));
    _logoutInProgress = false;
  }

  Future<void> _restoreSession() async {
    try {
      if (await TokenStorage.hasToken()) {
        final staff = await _repository.fetchProfile();
        if (_logoutInProgress || _deactivated || !await TokenStorage.hasToken()) {
          return;
        }
        final mode = await TokenStorage.getWorkMode();
        if (staff.id.isNotEmpty && mounted) {
          setState(() {
            _staff = staff;
            _authenticatedStaffIds = {
              staff.id,
              if (staff.authUserId != null) staff.authUserId!,
              if (staff.chatSenderId != null) staff.chatSenderId!,
            };
            _deactivated = false;
            _logoutInProgress = false;
            _selectedDepartment = staff.department;
            _departmentSelected = true;
            _workMode = mode == 'WORK_FROM_HOME' ? 'Work From Home' : 'Office';
            _loggedIn = true;
          });
        }
      }
    } finally {
      if (mounted) setState(() => _restoringSession = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_restoringSession) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!_departmentSelected) {
      return StaffDepartmentScreen(
        selectedDepartment: _selectedDepartment,
        onSelect: (department) => setState(() {
          _selectedDepartment = department;
          _departmentSelected = true;
        }),
      );
    }
    if (!_loggedIn) {
      return StaffLoginPage(
        selectedDepartment: _selectedDepartment!,
        onBack: () => setState(() {
          _departmentSelected = false;
        }),
        onSignIn: (email, password, workMode) async {
          final staff = await _repository.signIn(email, password,
              workMode: workMode, department: _selectedDepartment);
          final savedWorkMode = await TokenStorage.getWorkMode();
          final displayWorkMode =
              savedWorkMode == 'WORK_FROM_HOME' ? 'Work From Home' : 'Office';
          if (staff.role != Role.staff) {
            _repository.signOut();
            throw Exception('Not a staff account.');
          }
          if (_selectedDepartment != null &&
              _selectedDepartment!.trim().isNotEmpty) {
            final selectedKey = canonicalDepartmentKey(_selectedDepartment);
            final userKey = canonicalDepartmentKey(staff.department);
            final matches =
                (selectedKey.isNotEmpty && selectedKey == userKey) ||
                    staff.department.trim().toLowerCase() ==
                        _selectedDepartment!.trim().toLowerCase();
            if (!matches) {
              _repository.signOut();
              await TokenStorage.clearTokens();
              final actualDept = userKey == 'tech'
                  ? 'Tech'
                  : (userKey == 'telecalling'
                      ? 'Telecalling'
                      : (staff.department.isNotEmpty
                          ? staff.department
                          : 'another'));
              throw Exception(
                  'This account is registered under the $actualDept department. Please switch to the $actualDept workspace to sign in.');
            }
          }
          await _repository.recordStaffSignIn(StaffSignInRecord(
            staffId: staff.id,
            department: _selectedDepartment!,
            workMode: displayWorkMode,
            timestamp: DateTime.now(),
          ));
          final effectiveDept = (staff.department.isNotEmpty &&
                  staff.department != Department.all)
              ? staff.department
              : _selectedDepartment!;
          setState(() {
            _staff = staff;
            _authenticatedStaffIds = {
              staff.id,
              if (staff.authUserId != null) staff.authUserId!,
              if (staff.chatSenderId != null) staff.chatSenderId!,
            };
            _selectedDepartment = effectiveDept;
            _workMode = displayWorkMode;
            _workLocation = null;
            _loggedIn = true;
          });
        },
      );
    }
    final onLogout = () {
      StaffChatSocketService().disconnectAuthenticated();
      setState(() {
        _loggedIn = false;
        _repository.signOut();
        _staff = null;
        _workMode = 'Office';
        _workLocation = null;
        _departmentSelected = false;
        _selectedDepartment = null;
        _authenticatedStaffIds = {};
        _page = 0;
      });
    };
    return StaffHubShell(
      pageIndex: _page,
      department: _selectedDepartment!,
      staff: _staff!,
      workMode: _workMode,
      workLocation: _workLocation,
      repository: _repository,
      themeMode: widget.themeMode,
      onThemeModeChanged: widget.onThemeModeChanged,
      onNavigate: (index) => setState(() => _page = index),
      onLogout: onLogout,
    );
  }
}
