// ─── lib/daily_update_feedback.dart ───────────────────────────────────────────
// Staff side of the daily-update review workflow:
//   • DailyUpdatesFeedbackPage – own updates with review status, unread HR
//     feedback badges, PENDING/REVIEWED filter and dashboard counters.
//   • DailyUpdateDetailPage – one update with the HR comment thread; the staff
//     member can read HR feedback and existing replies.
// Part of staff_screens.dart so it shares the StaffHub theme colours.
// ─────────────────────────────────────────────────────────────────────────────

part of 'staff_screens.dart';

String _feedbackDay(DailyUpdate u) {
  final d = DateTime.tryParse(u.date) ?? u.createdAt;
  if (d == null) return u.date;
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec'
  ];
  return '${d.day} ${months[d.month - 1]} ${d.year}';
}

String _feedbackTime(BuildContext context, DateTime? t) =>
    t == null ? '' : TimeOfDay.fromDateTime(t).format(context);

/// "Pending review" / "Reviewed" pill.
class _ReviewStatusChip extends StatelessWidget {
  const _ReviewStatusChip({required this.reviewed});
  final bool reviewed;

  @override
  Widget build(BuildContext context) {
    final color = reviewed ? const Color(0xff16a34a) : const Color(0xffd97706);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(reviewed ? Icons.verified_outlined : Icons.schedule,
            size: 12, color: color),
        const SizedBox(width: 4),
        Text(reviewed ? 'Reviewed' : 'Pending review',
            style: TextStyle(
                fontSize: 11, fontWeight: FontWeight.w600, color: color)),
      ]),
    );
  }
}

/// Red "N new" badge for unread HR feedback.
class _UnreadFeedbackBadge extends StatelessWidget {
  const _UnreadFeedbackBadge({required this.count, this.long = false});
  final int count;
  final bool long;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();
    final label =
        long ? '$count new HR comment${count == 1 ? '' : 's'}' : '$count new';
    return Container(
      key: const Key('unread_feedback_badge'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xffdc2626),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(label,
          style: const TextStyle(
              fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white)),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
//  LIST PAGE
// ═════════════════════════════════════════════════════════════════════════════

class DailyUpdatesFeedbackPage extends StatefulWidget {
  const DailyUpdatesFeedbackPage({super.key, required this.repository});
  final HRRepository repository;

  @override
  State<DailyUpdatesFeedbackPage> createState() =>
      _DailyUpdatesFeedbackPageState();
}

class _DailyUpdatesFeedbackPageState extends State<DailyUpdatesFeedbackPage> {
  String? _filter; // null = all, 'PENDING', 'REVIEWED'
  List<DailyUpdate> _updates = const [];
  DailyUpdateSummary? _summary;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        widget.repository.fetchMyDailyUpdates(reviewStatus: _filter),
        widget.repository.fetchDailyUpdateSummary(),
      ]);
      if (!mounted) return;
      setState(() {
        _updates = results[0] as List<DailyUpdate>;
        _summary = results[1] as DailyUpdateSummary;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(DailyUpdate u) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => DailyUpdateDetailPage(
        repository: widget.repository,
        updateId: u.id,
      ),
    ));
    if (mounted) _load(); // badges / status may have changed
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        toolbarHeight: 76,
        backgroundColor: _bg,
        foregroundColor: _ink,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('My Work Updates',
                style: TextStyle(
                    fontSize: 20, fontWeight: FontWeight.w700, color: _ink)),
            const SizedBox(height: 2),
            Text('Track your daily work submissions and HR reviews',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: _muted)),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: IconButton(
              tooltip: 'Refresh',
              style: IconButton.styleFrom(
                backgroundColor: _surface,
                side: BorderSide(color: _line),
              ),
              icon: const Icon(Icons.refresh),
              onPressed: _loading ? null : _load,
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                _buildSummary(),
                const SizedBox(height: 20),
                _buildFilters(),
                const SizedBox(height: 12),
                if (_loading && _updates.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_error != null)
                  _ErrorBox(message: _error!, onRetry: _load)
                else if (_updates.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(
                      _filter == null
                          ? 'No work updates yet.'
                          : _filter == 'PENDING'
                              ? 'No updates waiting for review.'
                              : 'No reviewed updates yet.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: _muted, fontSize: 13),
                    ),
                  )
                else
                  for (final u in _updates) _buildUpdateTile(u),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSummary() {
    final s = _summary;
    return LayoutBuilder(builder: (context, constraints) {
      const gap = 14.0;
      final compact = constraints.maxWidth < 620;
      final cardWidth =
          compact ? constraints.maxWidth : (constraints.maxWidth - gap * 2) / 3;

      Widget tile({
        required String label,
        required String badge,
        required int? value,
        required Color color,
        required Color tint,
        required IconData icon,
        required Key key,
      }) =>
          SizedBox(
            width: cardWidth,
            child: Container(
              key: key,
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 15),
              decoration: BoxDecoration(
                color: tint,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: color.withValues(alpha: 0.25)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: _surface.withValues(alpha: 0.9),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, size: 17, color: color),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(badge.toUpperCase(),
                          style: TextStyle(
                              color: color,
                              fontSize: 9,
                              letterSpacing: 0.3,
                              fontWeight: FontWeight.w800)),
                    ),
                  ]),
                  const SizedBox(height: 14),
                  Text(label, style: TextStyle(fontSize: 12, color: _ink)),
                  const SizedBox(height: 2),
                  Text(value?.toString() ?? '–',
                      style: TextStyle(
                          fontSize: 27,
                          height: 1.05,
                          fontWeight: FontWeight.w800,
                          color: color)),
                ],
              ),
            ),
          );

      final cards = [
        tile(
          label: 'Total',
          badge: 'Overview',
          value: s?.totalUpdates,
          color: const Color(0xff7047eb),
          tint: const Color(0xfffffaff),
          icon: Icons.description_outlined,
          key: const Key('summary_total'),
        ),
        tile(
          label: 'Pending',
          badge: 'In queue',
          value: s?.pending,
          color: const Color(0xffdf7200),
          tint: const Color(0xfff0f6ff),
          icon: Icons.schedule_outlined,
          key: const Key('summary_pending'),
        ),
        tile(
          label: 'Reviewed',
          badge: 'Approved',
          value: s?.reviewed,
          color: const Color(0xff00966b),
          tint: const Color(0xffeeeaff),
          icon: Icons.verified_outlined,
          key: const Key('summary_reviewed'),
        ),
      ];
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: cards,
      );
    });
  }

  Widget _buildFilters() {
    Widget chip(String label, String? value) {
      final selected = _filter == value;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(label),
          selected: selected,
          onSelected: (_) {
            if (selected) return;
            setState(() => _filter = value);
            _load();
          },
          selectedColor: _ink,
          backgroundColor: _surface,
          side: BorderSide(color: selected ? _ink : _line),
          labelStyle: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: selected ? (_isDark ? Colors.black : Colors.white) : _ink),
          showCheckmark: false,
        ),
      );
    }

    return Wrap(children: [
      chip('All', null),
      chip('Pending', 'PENDING'),
      chip('Reviewed', 'REVIEWED'),
    ]);
  }

  Widget _buildUpdateTile(DailyUpdate u) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: _surface,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: () => _open(u),
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 18, 18, 18),
            decoration: BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                  color: u.unreadFeedbackCount > 0
                      ? const Color(0xffdc2626).withValues(alpha: 0.4)
                      : _line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          u.title.isNotEmpty ? u.title : 'Work update',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: _ink),
                        ),
                        const SizedBox(height: 7),
                        Text(u.updateText,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 13, height: 1.4, color: _muted)),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 12,
                          runSpacing: 7,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _ReviewStatusChip(reviewed: u.isReviewed),
                            Text(_feedbackDay(u),
                                style: TextStyle(fontSize: 11, color: _muted)),
                            if (u.commentCount > 0)
                              Row(mainAxisSize: MainAxisSize.min, children: [
                                Icon(Icons.chat_bubble_outline,
                                    size: 13, color: _muted),
                                const SizedBox(width: 5),
                                Text(
                                    '${u.commentCount} comment${u.commentCount == 1 ? '' : 's'}',
                                    style:
                                        TextStyle(fontSize: 11, color: _muted)),
                              ]),
                            _UnreadFeedbackBadge(count: u.unreadFeedbackCount),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: _surface,
                      shape: BoxShape.circle,
                      border: Border.all(color: _line),
                    ),
                    child: Icon(Icons.north_east, size: 17, color: _muted),
                  ),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xffffeeee),
        borderRadius: BorderRadius.circular(10),
        border:
            Border.all(color: const Color(0xffd84747).withValues(alpha: 0.3)),
      ),
      child: Row(children: [
        const Icon(Icons.error_outline, size: 16, color: Color(0xffd84747)),
        const SizedBox(width: 8),
        Expanded(
            child: Text(message,
                style:
                    const TextStyle(fontSize: 12, color: Color(0xffd84747)))),
        TextButton(onPressed: onRetry, child: const Text('Retry')),
      ]),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
//  DETAIL PAGE (HR comments + replies)
// ═════════════════════════════════════════════════════════════════════════════

class DailyUpdateDetailPage extends StatefulWidget {
  const DailyUpdateDetailPage({
    super.key,
    required this.repository,
    required this.updateId,
  });
  final HRRepository repository;
  final String updateId;

  @override
  State<DailyUpdateDetailPage> createState() => _DailyUpdateDetailPageState();
}

class _DailyUpdateDetailPageState extends State<DailyUpdateDetailPage> {
  final TextEditingController _replyController = TextEditingController();
  DailyUpdate? _update;
  List<DailyUpdateComment> _comments = const [];
  DailyUpdateComment? _replyTo;
  bool _loading = true;
  bool _sendingReply = false;
  String? _error;
  String? _replyError;
  String? _seenError;

  String _normaliseId(String? value) => (value ?? '').trim().toLowerCase();

  bool _isOwnReply(DailyUpdateComment comment) {
    if (comment.isFromHR || comment.isDeleted) return false;
    final user = widget.repository.currentUser.value;
    final authenticatedId = _normaliseId(user?.authUserId);
    return authenticatedId.isNotEmpty &&
        authenticatedId == _normaliseId(comment.authorId);
  }

  Future<void> _deleteReply(DailyUpdateComment comment) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete for Everyone?'),
        content: const Text(
            'This reply will be replaced with “This message was deleted” for everyone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              key: Key('confirm_delete_${comment.id}'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete for Everyone')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.repository
          .deleteDailyUpdateReply(widget.updateId, comment.id);
      if (mounted) await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not delete reply: $e')),
        );
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _load(markSeen: true);
  }

  Future<void> _load({bool markSeen = false}) async {
    setState(() {
      _loading = true;
      _error = null;
      _seenError = null;
    });
    try {
      final update = await widget.repository.fetchDailyUpdate(widget.updateId);
      final comments =
          await widget.repository.fetchDailyUpdateComments(widget.updateId);
      if (!mounted) return;
      setState(() {
        _update = update;
        _comments = comments;
        _error = null;
      });
      // Mark feedback read only after the conversation loaded and its HR
      // messages have had a frame to appear on screen.
      if (markSeen && comments.any((comment) => comment.isFromHR)) {
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted) return;
        try {
          await widget.repository.markDailyUpdateFeedbackSeen(widget.updateId);
          if (!mounted) return;
          setState(() => _update = update.copyWith(unreadFeedbackCount: 0));
          await Future.wait([
            widget.repository.fetchDailyUpdateUnreadCount(),
            widget.repository.fetchDailyUpdateSummary(),
          ]);
        } catch (_) {
          if (mounted) {
            setState(() => _seenError =
                'Feedback was opened, but its unread status could not be refreshed.');
          }
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _replyController.dispose();
    super.dispose();
  }

  Future<void> _sendReply() async {
    final target = _replyTo;
    final text = _replyController.text.trim();
    if (target == null || target.id.isEmpty || text.isEmpty || _sendingReply) {
      return;
    }
    setState(() {
      _sendingReply = true;
      _replyError = null;
    });
    try {
      await widget.repository.replyToDailyUpdate(
        widget.updateId,
        text,
        parentId: target.id,
      );
      _replyController.clear();
      setState(() => _replyTo = null);
      await _load();
    } catch (e) {
      if (mounted) {
        setState(
            () => _replyError = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _sendingReply = false);
    }
  }

  /// Keep comments in backend chronology; replies remain visibly indented.
  List<(DailyUpdateComment, int)> get _thread {
    final comments = _comments.indexed.toList();
    comments.sort((a, b) {
      final aTime = a.$2.createdAt;
      final bTime = b.$2.createdAt;
      if (aTime == null) return bTime == null ? a.$1.compareTo(b.$1) : 1;
      if (bTime == null) return -1;
      final byTime = aTime.compareTo(bTime);
      return byTime == 0 ? a.$1.compareTo(b.$1) : byTime;
    });
    return comments
        .map((entry) => (entry.$2, entry.$2.parentId == null ? 0 : 1))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final u = _update;
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _surface,
        foregroundColor: _ink,
        elevation: 0,
        title: Text('Work Update',
            style: TextStyle(
                fontSize: 18, fontWeight: FontWeight.w700, color: _ink)),
      ),
      body: _loading && u == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null && u == null
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: _ErrorBox(
                      message: _error!, onRetry: () => _load(markSeen: true)),
                )
              : Column(
                  children: [
                    Expanded(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 760),
                          child: ListView(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                            children: [
                              if (u != null) _buildUpdateCard(u),
                              const SizedBox(height: 18),
                              Row(children: [
                                Text('HR Feedback',
                                    style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: _ink)),
                                const SizedBox(width: 10),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 9, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: _surface,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(color: _line),
                                  ),
                                  child: Text(
                                    '${_comments.length} comments',
                                    style:
                                        TextStyle(fontSize: 11, color: _muted),
                                  ),
                                ),
                              ]),
                              const SizedBox(height: 12),
                              if (_loading && u != null)
                                const LinearProgressIndicator(),
                              if (_error != null) ...[
                                const SizedBox(height: 8),
                                _ErrorBox(
                                    message: _error!,
                                    onRetry: () => _load(markSeen: true)),
                              ],
                              if (_seenError != null) ...[
                                const SizedBox(height: 8),
                                Text(_seenError!,
                                    style: const TextStyle(
                                        color: Color(0xffd84747),
                                        fontSize: 12)),
                              ],
                              if (_comments.isEmpty && _error == null)
                                Text(
                                  'No feedback from HR yet.',
                                  style: TextStyle(fontSize: 13, color: _muted),
                                )
                              else if (_error == null)
                                for (final (c, depth) in _thread)
                                  _buildComment(c, depth),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
      bottomNavigationBar: _replyTo != null
          ? SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_replyTo != null)
                          Row(children: [
                            Expanded(
                              child: Text(
                                'Replying to ${_replyTo!.authorName.isEmpty ? 'HR' : _replyTo!.authorName}',
                                style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: _ink),
                              ),
                            ),
                            IconButton(
                              key: const Key('reply_cancel'),
                              tooltip: 'Cancel reply',
                              onPressed: _sendingReply
                                  ? null
                                  : () => setState(() => _replyTo = null),
                              icon: const Icon(Icons.close, size: 18),
                            ),
                          ]),
                        Row(children: [
                          Expanded(
                            child: TextField(
                              key: const Key('reply_input'),
                              controller: _replyController,
                              minLines: 1,
                              maxLines: 4,
                              enabled: !_sendingReply && _replyTo != null,
                              decoration: InputDecoration(
                                hintText: _replyTo == null
                                    ? 'Choose an HR comment to reply to'
                                    : 'Write a reply…',
                                filled: true,
                                fillColor: _surface,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  borderSide: BorderSide(color: _line),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            key: const Key('reply_send'),
                            onPressed: _sendingReply || _replyTo == null
                                ? null
                                : _sendReply,
                            style: FilledButton.styleFrom(
                              backgroundColor: _primaryAccent,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                            child:
                                Row(mainAxisSize: MainAxisSize.min, children: [
                              Text(_sendingReply ? 'Sending…' : 'Send'),
                              const SizedBox(width: 6),
                              const Icon(Icons.arrow_forward, size: 16),
                            ]),
                          ),
                        ]),
                        if (_replyError != null) ...[
                          const SizedBox(height: 6),
                          Text(_replyError!,
                              style: const TextStyle(
                                  color: Color(0xffd84747), fontSize: 12)),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            )
          : null,
    );
  }

  Widget _buildUpdateCard(DailyUpdate u) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: _primaryAccent.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(11),
              ),
              child:
                  Icon(Icons.folder_outlined, color: _primaryAccent, size: 20),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(u.title.isNotEmpty ? u.title : 'Work update',
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: _ink)),
                    const SizedBox(height: 3),
                    Text(
                      '${_feedbackDay(u)}${u.createdAt != null ? ' · ${_feedbackTime(context, u.createdAt)}' : ''}',
                      style: TextStyle(fontSize: 11, color: _muted),
                    ),
                  ]),
            ),
            const SizedBox(width: 8),
            _ReviewStatusChip(reviewed: u.isReviewed),
          ]),
          const SizedBox(height: 16),
          Divider(height: 1, color: _line),
          const SizedBox(height: 15),
          Text(u.updateText,
              style: TextStyle(fontSize: 14, height: 1.5, color: _ink)),
        ],
      ),
    );
  }

  Widget _buildComment(DailyUpdateComment c, int depth) {
    final fromHr = c.isFromHR;
    final accent = fromHr ? const Color(0xffdce5ff) : _line;
    return Padding(
      key: Key('comment_${c.id}'),
      padding: EdgeInsets.only(left: depth == 0 ? 0 : 20, bottom: 10),
      child: depth == 0
          ? Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: accent),
              ),
              child:
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: const Color(0xff3f3f46),
                  child: Text(
                    (c.authorName.isNotEmpty ? c.authorName : 'HR')
                        .trim()
                        .split(RegExp(r'\s+'))
                        .take(2)
                        .map((part) => part.isEmpty ? '' : part[0])
                        .join()
                        .toUpperCase(),
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: _buildCommentContent(c, true)),
              ]),
            )
          : Container(
              margin: const EdgeInsets.only(left: 0),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: _line),
              ),
              child:
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                CircleAvatar(
                  radius: 14,
                  backgroundColor: _bg,
                  child: Text('Y', style: TextStyle(color: _ink, fontSize: 11)),
                ),
                const SizedBox(width: 12),
                Expanded(child: _buildCommentContent(c, false)),
              ]),
            ),
    );
  }

  Widget _buildCommentContent(DailyUpdateComment c, bool fromHr) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              fromHr ? (c.authorName.isNotEmpty ? c.authorName : 'HR') : 'You',
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w700, color: _ink),
            ),
            if (fromHr)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xff3f3f46),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(c.authorRole == 'SUPER_ADMIN' ? 'ADMIN' : 'HR',
                    style: const TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        color: Colors.white)),
              ),
            Text(
              '${_feedbackTime(context, c.createdAt)}${c.isEdited ? ' · edited' : ''}',
              style: TextStyle(fontSize: 10, color: _muted),
            ),
          ],
        ),
        const SizedBox(height: 7),
        Text(
          c.isDeleted ? 'This message was deleted' : c.text,
          style: TextStyle(
              fontSize: 13,
              height: 1.45,
              color: _ink,
              fontStyle: c.isDeleted ? FontStyle.italic : FontStyle.normal),
        ),
        if (fromHr && !c.isDeleted && c.id.isNotEmpty) ...[
          const SizedBox(height: 5),
          TextButton.icon(
            key: Key('reply_to_${c.id}'),
            onPressed: () => setState(() {
              _replyTo = c;
              _replyError = null;
            }),
            style: TextButton.styleFrom(
              foregroundColor: _primaryAccent,
              padding: EdgeInsets.zero,
              minimumSize: const Size(0, 28),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            icon: const Icon(Icons.reply, size: 14),
            label: const Text('Reply'),
          ),
        ],
        if (_isOwnReply(c))
          Align(
            alignment: Alignment.centerRight,
            child: PopupMenuButton<String>(
              key: Key('reply_menu_${c.id}'),
              tooltip: 'Reply options',
              onSelected: (value) {
                if (value == 'delete') _deleteReply(c);
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'delete',
                  child: Text('Delete for Everyone'),
                ),
              ],
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(Icons.more_horiz, size: 18),
              ),
            ),
          ),
      ],
    );
  }
}
