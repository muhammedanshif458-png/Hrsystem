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
  DailyUpdate? _update;
  List<DailyUpdateComment> _comments = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(markSeen: true);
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
                                  'No feedback from HR yet.',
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
                          ],
                        ),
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

}
