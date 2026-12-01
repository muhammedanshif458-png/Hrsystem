// ─── lib/daily_update_feedback.dart ───────────────────────────────────────────
// Staff side of the daily-update review workflow:
//   • DailyUpdatesFeedbackPage – own updates with review status, unread HR
//     feedback badges, PENDING/REVIEWED filter and dashboard counters.
//   • DailyUpdateDetailPage – one update with the HR comment thread; the staff
//     member can reply (after HR commented), edit or delete their own replies.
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
        backgroundColor: _surface,
        foregroundColor: _ink,
        elevation: 0,
        title: Text('My Work Updates',
            style: TextStyle(
                fontSize: 18, fontWeight: FontWeight.w700, color: _ink)),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                _buildSummary(),
                const SizedBox(height: 16),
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
    Widget tile(String label, int? value, {Color? accent, Key? key}) =>
        Expanded(
          child: Container(
            key: key,
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
            decoration: BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _line),
            ),
            child: Column(children: [
              Text(value?.toString() ?? '–',
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: accent ?? _ink)),
              const SizedBox(height: 2),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: _muted)),
            ]),
          ),
        );
    return Row(children: [
      tile('Total', s?.totalUpdates, key: const Key('summary_total')),
      const SizedBox(width: 8),
      tile('Pending', s?.pending, accent: const Color(0xffd97706)),
      const SizedBox(width: 8),
      tile('Reviewed', s?.reviewed, accent: const Color(0xff16a34a)),
      const SizedBox(width: 8),
      tile('New feedback', s?.unreadFeedback,
          accent: (s?.unreadFeedback ?? 0) > 0 ? const Color(0xffdc2626) : null,
          key: const Key('summary_unread')),
    ]);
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
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _open(u),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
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
                    child: Text(
                      u.title.isNotEmpty ? u.title : 'Work update',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: _ink),
                    ),
                  ),
                  _UnreadFeedbackBadge(count: u.unreadFeedbackCount),
                ]),
                const SizedBox(height: 4),
                Text(u.updateText,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, height: 1.4, color: _ink)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _ReviewStatusChip(reviewed: u.isReviewed),
                    Text(_feedbackDay(u),
                        style: TextStyle(fontSize: 11, color: _muted)),
                    if (u.commentCount > 0)
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.chat_bubble_outline,
                            size: 12, color: _muted),
                        const SizedBox(width: 4),
                        Text(
                            '${u.commentCount} comment${u.commentCount == 1 ? '' : 's'}',
                            style: TextStyle(fontSize: 11, color: _muted)),
                      ]),
                  ],
                ),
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
  final _replyController = TextEditingController();
  DailyUpdate? _update;
  List<DailyUpdateComment> _comments = const [];
  bool _loading = true;
  bool _sending = false;
  String? _error;

  /// HR comment the reply is attached to (defaults to the latest HR comment).
  String? _replyToId;

  @override
  void initState() {
    super.initState();
    _load(markSeen: true);
  }

  @override
  void dispose() {
    _replyController.dispose();
    super.dispose();
  }

  Future<void> _load({bool markSeen = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final update = await widget.repository.fetchDailyUpdate(widget.updateId);
      final comments =
          await widget.repository.fetchDailyUpdateComments(widget.updateId);
      if (!mounted) return;
      setState(() {
        _update = update;
        _comments = comments;
      });
      // Opening the page means the staff member has seen the HR feedback.
      if (markSeen && update.unreadFeedbackCount > 0) {
        try {
          await widget.repository.markDailyUpdateFeedbackSeen(widget.updateId);
        } catch (_) {
          // Not critical: the badge simply stays until the next visit.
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

  bool get _canReply => _comments.any((c) => c.isFromHR);

  DailyUpdateComment? get _replyTarget {
    final hr = _comments.where((c) => c.isFromHR).toList();
    if (hr.isEmpty) return null;
    return hr.firstWhere((c) => c.id == _replyToId, orElse: () => hr.last);
  }

  // Staff only see their own updates, and only the owner can reply on an
  // update, so every STAFF comment here is the signed-in user's own reply.
  bool _isMine(DailyUpdateComment c) => c.authorRole == 'STAFF';

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _sendReply() async {
    final text = _replyController.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await widget.repository.replyToDailyUpdate(widget.updateId, text,
          parentId: _replyTarget?.id);
      _replyController.clear();
      _replyToId = null;
      await _load();
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _editReply(DailyUpdateComment c) async {
    final controller = TextEditingController(text: c.text);
    final newText = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit reply'),
        content: TextField(
          key: const Key('edit_reply_input'),
          controller: controller,
          autofocus: true,
          minLines: 2,
          maxLines: 6,
          maxLength: 2000,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text.trim()),
              child: const Text('Save')),
        ],
      ),
    );
    // Dispose after the dialog's closing animation has finished with it.
    WidgetsBinding.instance.addPostFrameCallback((_) => controller.dispose());
    if (newText == null || newText.isEmpty || newText == c.text) return;
    try {
      await widget.repository
          .editDailyUpdateReply(widget.updateId, c.id, newText);
      await _load();
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _deleteReply(DailyUpdateComment c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete reply?'),
        content: const Text('This reply will be removed for you and HR.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete',
                  style: TextStyle(color: Color(0xffdc2626)))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.repository.deleteDailyUpdateReply(widget.updateId, c.id);
      await _load();
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  /// Top-level comments in order, each followed by its replies (one level).
  List<(DailyUpdateComment, int)> get _thread {
    final ids = _comments.map((c) => c.id).toSet();
    final roots =
        _comments.where((c) => c.parentId == null || !ids.contains(c.parentId));
    final out = <(DailyUpdateComment, int)>[];
    void addWithReplies(DailyUpdateComment c, int depth) {
      out.add((c, depth));
      for (final r in _comments.where((x) => x.parentId == c.id)) {
        addWithReplies(r, depth < 1 ? depth + 1 : 1);
      }
    }

    for (final r in roots) {
      addWithReplies(r, 0);
    }
    return out;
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
                  child: _ErrorBox(message: _error!, onRetry: _load),
                )
              : Column(
                  children: [
                    Expanded(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 760),
                          child: ListView(
                            padding: const EdgeInsets.all(16),
                            children: [
                              if (u != null) _buildUpdateCard(u),
                              const SizedBox(height: 20),
                              Text('HR Feedback',
                                  style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: _ink)),
                              const SizedBox(height: 10),
                              if (_comments.isEmpty)
                                Text(
                                  'No feedback from HR yet. You can reply once HR comments on this update.',
                                  style: TextStyle(fontSize: 13, color: _muted),
                                )
                              else
                                for (final (c, depth) in _thread)
                                  _buildComment(c, depth),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (_canReply) _buildComposer(),
                  ],
                ),
    );
  }

  Widget _buildUpdateCard(DailyUpdate u) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text(u.title.isNotEmpty ? u.title : 'Work update',
                  style: TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700, color: _ink)),
            ),
            _ReviewStatusChip(reviewed: u.isReviewed),
          ]),
          const SizedBox(height: 4),
          Text(
            '${_feedbackDay(u)}${u.createdAt != null ? ' · ${_feedbackTime(context, u.createdAt)}' : ''}',
            style: TextStyle(fontSize: 11, color: _muted),
          ),
          const SizedBox(height: 10),
          Text(u.updateText,
              style: TextStyle(fontSize: 14, height: 1.5, color: _ink)),
        ],
      ),
    );
  }

  Widget _buildComment(DailyUpdateComment c, int depth) {
    final fromHr = c.isFromHR;
    final mine = !fromHr && _isMine(c);
    final accent = fromHr ? _primaryAccent : _muted;
    return Padding(
      key: Key('comment_${c.id}'),
      padding: EdgeInsets.only(left: depth * 24.0, bottom: 10),
      // Uniform border (required with rounded corners) + a separate accent
      // strip on the left: blue for HR feedback, grey for the staff reply.
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: fromHr ? _primaryAccent.withValues(alpha: 0.07) : _surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _line),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 3, color: accent),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  fromHr
                                      ? (c.authorName.isNotEmpty
                                          ? c.authorName
                                          : 'HR')
                                      : 'You',
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: _ink),
                                ),
                                if (fromHr)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: _primaryAccent,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                        c.authorRole == 'SUPER_ADMIN'
                                            ? 'ADMIN'
                                            : 'HR',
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
                            const SizedBox(height: 4),
                            Text(c.text,
                                style: TextStyle(
                                    fontSize: 13, height: 1.45, color: _ink)),
                            if (fromHr && _canReply)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton(
                                  style: TextButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    minimumSize: const Size(0, 28),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  onPressed: () =>
                                      setState(() => _replyToId = c.id),
                                  child: Text('Reply',
                                      style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: _primaryAccent)),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (mine)
                        PopupMenuButton<String>(
                          key: Key('reply_menu_${c.id}'),
                          tooltip: 'Reply options',
                          icon: Icon(Icons.more_vert, size: 18, color: _muted),
                          onSelected: (v) =>
                              v == 'edit' ? _editReply(c) : _deleteReply(c),
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'edit', child: Text('Edit')),
                            PopupMenuItem(
                                value: 'delete', child: Text('Delete')),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildComposer() {
    final target = _replyTarget;
    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: _surface,
          border: Border(top: BorderSide(color: _line)),
        ),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (target != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6, left: 4),
                    child: Text(
                      'Replying to ${target.authorName.isNotEmpty ? target.authorName : 'HR'}: "${target.text.length > 60 ? '${target.text.substring(0, 60)}…' : target.text}"',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: _muted),
                    ),
                  ),
                Row(children: [
                  Expanded(
                    child: TextField(
                      key: const Key('reply_input'),
                      controller: _replyController,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 2000,
                      enabled: !_sending,
                      style: TextStyle(fontSize: 14, color: _ink),
                      decoration: InputDecoration(
                        hintText: 'Write a reply to HR…',
                        counterText: '',
                        isDense: true,
                        filled: true,
                        fillColor: _cardAlt,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: _line),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: _line),
                        ),
                      ),
                      onSubmitted: (_) => _sendReply(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 44,
                    child: FilledButton(
                      key: const Key('reply_send'),
                      onPressed: _sending ? null : _sendReply,
                      style: FilledButton.styleFrom(
                        backgroundColor:
                            _isDark ? _primaryAccent : Colors.black,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      child: _sending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white))
                          : const Text('Send'),
                    ),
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
