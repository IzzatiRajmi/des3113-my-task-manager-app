import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'login_screen.dart'; // for AppColors
import 'task_form_screen.dart';

class TaskListScreen extends StatefulWidget {
  const TaskListScreen({super.key});

  @override
  State<TaskListScreen> createState() => _TaskListScreenState();
}

class _TaskListScreenState extends State<TaskListScreen> {
  // The day currently selected — tasks shown below are filtered to this day.
  DateTime _selectedDate = DateTime(
    DateTime.now().year,
    DateTime.now().month,
    DateTime.now().day,
  );

  // The month currently displayed in the calendar grid.
  // Can differ from _selectedDate's month when browsing with arrows.
  late DateTime _visibleMonth = DateTime(_selectedDate.year, _selectedDate.month);

  // When true, the task grid below shows every task regardless of date.
  // When false (default), it shows only tasks due on _selectedDate.
  bool _showAllTasks = false;

  static const _cardPalette = [
    AppColors.cardLight,
    AppColors.cardSoft,
  ];

  void _goToPreviousMonth() {
    setState(() {
      _visibleMonth = DateTime(_visibleMonth.year, _visibleMonth.month - 1);
    });
  }

  void _goToNextMonth() {
    setState(() {
      _visibleMonth = DateTime(_visibleMonth.year, _visibleMonth.month + 1);
    });
  }

  
  // leading/trailing blanks so the grid aligns Monday-first.
  List<DateTime?> get _monthCells {
    final firstOfMonth = DateTime(_visibleMonth.year, _visibleMonth.month, 1);
    final daysInMonth =
        DateTime(_visibleMonth.year, _visibleMonth.month + 1, 0).day;
    // weekday: Mon=1 ... Sun=7. 
    final leadingBlanks = firstOfMonth.weekday - 1;

    final cells = <DateTime?>[];
    cells.addAll(List.filled(leadingBlanks, null));
    for (int day = 1; day <= daysInMonth; day++) {
      cells.add(DateTime(_visibleMonth.year, _visibleMonth.month, day));
    }
    // Pad to a full final week row.
    while (cells.length % 7 != 0) {
      cells.add(null);
    }
    return cells;
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    final startOfDay = _selectedDate;
    final endOfDay = _selectedDate.add(const Duration(days: 1));

    // Query for the single selected day's tasks.
    final dayTasksQuery = FirebaseFirestore.instance
        .collection('tasks')
        .where('userId', isEqualTo: user?.uid)
        .where('dueDate', isGreaterThanOrEqualTo: Timestamp.fromDate(startOfDay))
        .where('dueDate', isLessThan: Timestamp.fromDate(endOfDay))
        .orderBy('dueDate');

    // Query for every task the user owns, regardless of date.
    final allTasksQuery = FirebaseFirestore.instance
        .collection('tasks')
        .where('userId', isEqualTo: user?.uid)
        .orderBy('dueDate');

    // Pick whichever query matches the active toggle.
    final activeTasksQuery = _showAllTasks ? allTasksQuery : dayTasksQuery;

    // Query for the whole visible month's tasks 
    final monthStart = DateTime(_visibleMonth.year, _visibleMonth.month, 1);
    final monthEnd = DateTime(_visibleMonth.year, _visibleMonth.month + 1, 1);
    final monthTasksQuery = FirebaseFirestore.instance
        .collection('tasks')
        .where('userId', isEqualTo: user?.uid)
        .where('dueDate', isGreaterThanOrEqualTo: Timestamp.fromDate(monthStart))
        .where('dueDate', isLessThan: Timestamp.fromDate(monthEnd));

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: SingleChildScrollView(
                child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _monthLabel(_visibleMonth),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textDark,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.logout,
                            color: Color.fromARGB(255, 6, 6, 6), size: 33),
                        onPressed: () => FirebaseAuth.instance.signOut(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  StreamBuilder<QuerySnapshot>(
                    stream: monthTasksQuery.snapshots(),
                    builder: (context, monthSnapshot) {
                      final daysWithTasks = <int>{};
                      if (monthSnapshot.hasData) {
                        for (final doc in monthSnapshot.data!.docs) {
                          final data = doc.data() as Map<String, dynamic>;
                          final ts = data['dueDate'] as Timestamp?;
                          if (ts != null) {
                            daysWithTasks.add(ts.toDate().day);
                          }
                        }
                      }
                      return _buildMonthGrid(daysWithTasks);
                    },
                  ),
                  const SizedBox(height: 14),
                  _buildToggleButtons(),
                  const SizedBox(height: 14),
                  Text(
                    _showAllTasks
                        ? 'All tasks'
                        : 'Tasks - ${_selectedDate.day} ${_monthLabelShort(_selectedDate)}',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textDark,
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Fixed height instead of Expanded, since this whole
                  // screen now scrolls — Expanded only works when the
                  // parent has a bounded/fixed height to share out.
                  SizedBox(
                    height: 220,
                    child: StreamBuilder<QuerySnapshot>(
                      stream: activeTasksQuery.snapshots(),
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return Center(child: Text('Error: ${snapshot.error}'));
                        }
                        if (snapshot.connectionState == ConnectionState.waiting) {
                          return const Center(child: CircularProgressIndicator());
                        }
                        final docs = snapshot.data?.docs ?? [];
                        return _buildTaskGrid(docs);
                      },
                    ),
                  ),
                  // Extra bottom space so the floating + button never
                  // visually overlaps the last row of tasks.
                  const SizedBox(height: 80),
                ],
                ),
              ),
            ),
            // Floating add button — always visible, doesn't scroll with the grid.
            Positioned(
              bottom: 16,
              right: 16,
              child: GestureDetector(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) =>
                        TaskFormScreen(defaultDueDate: _selectedDate),
                  ),
                ),
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: const BoxDecoration(
                    color: AppColors.accent,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.add, color: Colors.white, size: 30),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMonthGrid(Set<int> daysWithTasks) {
    final cells = _monthCells;
    final today = DateTime.now();

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: const Icon(Icons.chevron_left,
                    color: AppColors.textMuted, size: 18),
                onPressed: _goToPreviousMonth,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
              ),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.chevron_right,
                    color: AppColors.textMuted, size: 18),
                onPressed: _goToNextMonth,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
              ),
            ],
          ),
          Row(
            children: const ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su']
                .map((d) => Expanded(
                      child: Center(
                        child: Text(
                          d,
                          style: const TextStyle(
                              fontSize: 10, color: AppColors.textMuted),
                        ),
                      ),
                    ))
                .toList(),
          ),
          const SizedBox(height: 6),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              childAspectRatio: 1.6,
            ),
            itemCount: cells.length,
            itemBuilder: (context, index) {
              final date = cells[index];
              if (date == null) return const SizedBox.shrink();

              final isSelected = _isSameDay(date, _selectedDate);
              final isToday = _isSameDay(date, today);
              final hasTask = daysWithTasks.contains(date.day);

              return GestureDetector(
                onTap: () => setState(() {
                  _selectedDate = date;
                  _showAllTasks = false;
                }),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppColors.accent
                            : (isToday ? AppColors.cardLight : Colors.transparent),
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '${date.day}',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight:
                              isSelected ? FontWeight.w600 : FontWeight.w400,
                          color: isSelected ? Colors.white : AppColors.textDark,
                        ),
                      ),
                    ),
                    const SizedBox(height: 1),
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: hasTask
                            ? AppColors.accent
                            : Colors.transparent,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildToggleButtons() {
    return Row(
      children: [
        GestureDetector(
          onTap: () => setState(() => _showAllTasks = false),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: !_showAllTasks ? AppColors.accent : Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: !_showAllTasks
                  ? null
                  : Border.all(color: AppColors.accent, width: 1.2),
            ),
            child: Text(
              'By date',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: !_showAllTasks ? Colors.white : AppColors.accent,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: () => setState(() => _showAllTasks = true),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: _showAllTasks ? AppColors.accent : Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: _showAllTasks
                  ? null
                  : Border.all(color: AppColors.accent, width: 1.2),
            ),
            child: Text(
              'Show all tasks',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _showAllTasks ? Colors.white : AppColors.accent,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTaskGrid(List<QueryDocumentSnapshot> docs) {
    if (docs.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.task_alt,
                size: 56, color: AppColors.textMuted.withValues(alpha: 0.5)),
            const SizedBox(height: 10),
             Text(
              _showAllTasks
                  ? 'No tasks yet.\nTap + to add one.'
                  : 'No tasks for this day.\nTap + to add one.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textMuted, fontSize: 13),
            ),
          ],
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.only(bottom: 80),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 1.6,
      ),
      itemCount: docs.length,
      itemBuilder: (context, index) {
        final doc = docs[index];
        final data = doc.data() as Map<String, dynamic>;
        final title = data['title'] ?? '';
        final description = data['description'] ?? '';
        final isDone = data['isDone'] ?? false;
        final dueTimestamp = data['dueDate'] as Timestamp?;

        final bgColor =
            isDone ? AppColors.cardDark : _cardPalette[index % 2];
        final isDarkCard = bgColor == AppColors.cardDark;

        return GestureDetector(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => TaskFormScreen(
                taskId: doc.id,
                existingTitle: title,
                existingDescription: description,
                existingDueDate: dueTimestamp?.toDate(),
              ),
            ),
          ),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isDarkCard ? Colors.white : AppColors.textDark,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => _confirmDelete(context, doc.id),
                      child: Icon(
                        Icons.delete_outline,
                        size: 25,
                        color: isDarkCard
                            ? Colors.white.withValues(alpha: 0.7)
                            : AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isDone ? 'Done' : 'Pending',
                          style: TextStyle(
                            fontSize: 11,
                            color: isDarkCard
                                ? Colors.white.withValues(alpha: 0.7)
                                : AppColors.textMuted,
                          ),
                        ),
                        if (dueTimestamp != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            'Due ${_formatShortDate(dueTimestamp.toDate())}',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w500,
                              color: isDarkCard
                                  ? Colors.white.withValues(alpha: 0.85)
                                  : AppColors.accent,
                            ),
                          ),
                        ],
                      ],
                    ),
                    GestureDetector(
                      onTap: () => FirebaseFirestore.instance
                          .collection('tasks')
                          .doc(doc.id)
                          .update({'isDone': !isDone}),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isDarkCard
                              ? Colors.white.withValues(alpha: 0.15)
                              : Colors.white,
                        ),
                        child: Icon(
                          isDone ? Icons.check : Icons.circle_outlined,
                          size: 19,
                          color: isDarkCard ? Colors.white : AppColors.accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _confirmDelete(BuildContext context, String taskId) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete task'),
        content: const Text('Are you sure you want to delete this task?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel', style: TextStyle(color: AppColors.textMuted)),
          ),
          TextButton(
            onPressed: () {
              FirebaseFirestore.instance.collection('tasks').doc(taskId).delete();
              Navigator.pop(context);
            },
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  String _monthLabel(DateTime date) {
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December'
    ];
    return '${months[date.month - 1]} ${date.year}';
  }

  String _monthLabelShort(DateTime date) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return months[date.month - 1];
  }

  // Compact "27 Jun" style date, used on task cards.
  String _formatShortDate(DateTime date) {
    return '${date.day} ${_monthLabelShort(date)}';
  }
}