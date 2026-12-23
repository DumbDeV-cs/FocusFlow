import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const FocusFlowApp());

abstract final class AppColors {
  static const violet = Color(0xFF7766F6);
  static const violetLight = Color(0xFF8B7DFF);
  static const ringViolet = Color(0xFF9C91FF);
  static const ink = Color(0xFF17213B);
  static const muted = Color(0xFF7D869C); // Slightly higher contrast on light surfaces
  static const canvas = Color(0xFFF5F6FC);
  static const reminderBg = Color(0xFFEAE8FF);
  static const teal = Color(0xFF39B89A);
  static const amber = Color(0xFFF0A44B);
}

class FocusFlowApp extends StatelessWidget {
  const FocusFlowApp({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.violet,
      surface: AppColors.canvas,
    );
    return MaterialApp(
      title: 'FocusFlow',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        scaffoldBackgroundColor: AppColors.canvas,
      ),
      home: const HomePage(),
    );
  }
}

@immutable
class FocusTask {
  const FocusTask({
    required this.id,
    required this.title,
    this.done = false,
  });

  final String id;
  final String title;
  final bool done;

  FocusTask copyWith({String? id, String? title, bool? done}) => FocusTask(
        id: id ?? this.id,
        title: title ?? this.title,
        done: done ?? this.done,
      );

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'done': done};

  factory FocusTask.fromJson(Map<String, dynamic> json) => FocusTask(
        id: json['id'] as String,
        title: json['title'] as String,
        done: json['done'] as bool? ?? false,
      );
}

class FocusStats {
  const FocusStats({this.focusMinutes = 0, this.sessions = 0});

  final int focusMinutes;
  final int sessions;

  FocusStats copyWith({int? focusMinutes, int? sessions}) => FocusStats(
        focusMinutes: focusMinutes ?? this.focusMinutes,
        sessions: sessions ?? this.sessions,
      );
}

class FocusStorage {
  static const _kFocusMinutes = 'focus_minutes';
  static const _kSessions = 'sessions';
  static const _kTasks = 'tasks_json';
  static const _kDurationMinutes = 'duration_minutes';

  Future<({FocusStats stats, List<FocusTask> tasks, int durationMinutes})> load() async {
    final prefs = await SharedPreferences.getInstance();
    final stats = FocusStats(
      focusMinutes: prefs.getInt(_kFocusMinutes) ?? 0,
      sessions: prefs.getInt(_kSessions) ?? 0,
    );
    final durationMinutes = prefs.getInt(_kDurationMinutes) ?? 25;

    final rawTasks = prefs.getString(_kTasks);
    final tasks = <FocusTask>[];
    if (rawTasks != null) {
      try {
        final decoded = jsonDecode(rawTasks) as List<dynamic>;
        for (final item in decoded) {
          if (item is Map<String, dynamic>) {
            tasks.add(FocusTask.fromJson(item));
          }
        }
      } on FormatException {
        // Ignore corrupted task payload.
      }
    }
    return (stats: stats, tasks: tasks, durationMinutes: durationMinutes);
  }

  Future<void> saveStats(FocusStats stats) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kFocusMinutes, stats.focusMinutes);
    await prefs.setInt(_kSessions, stats.sessions);
  }

  Future<void> saveTasks(List<FocusTask> tasks) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kTasks,
      jsonEncode(tasks.map((t) => t.toJson()).toList()),
    );
  }

  Future<void> saveDurationMinutes(int minutes) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kDurationMinutes, minutes);
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  static const _durations = [15, 25, 45, 60];

  final FocusStorage _storage = FocusStorage();
  final TextEditingController _taskController = TextEditingController();

  int _durationMinutes = 25;
  Duration _pausedRemaining = const Duration(minutes: 25);
  DateTime? _endTime;
  Timer? _ticker;
  bool _completionDialogOpen = false;

  FocusStats _stats = const FocusStats();
  List<FocusTask> _tasks = const [];

  bool get _running => _endTime != null;

  Duration get _remaining {
    final end = _endTime;
    if (end == null) return _pausedRemaining;
    final diff = end.difference(DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  double get _progress {
    final totalSeconds = _durationMinutes * 60;
    if (totalSeconds <= 0) return 0;
    return (_remaining.inSeconds / totalSeconds).clamp(0.0, 1.0);
  }

  String get _clock {
    final totalSeconds = _remaining.inSeconds;
    final mins = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadState();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      _ticker?.cancel();
      _ticker = null;
    } else if (state == AppLifecycleState.resumed && _running) {
      if (_remaining == Duration.zero) {
        _completeSession();
      } else {
        _startTicker();
        setState(() {});
      }
    }
  }

  Future<void> _loadState() async {
    final loaded = await _storage.load();
    if (!mounted) return;
    final validDuration =
        _durations.contains(loaded.durationMinutes) ? loaded.durationMinutes : 25;
    setState(() {
      _stats = loaded.stats;
      _tasks = loaded.tasks;
      if (!_running) {
        _durationMinutes = validDuration;
        _pausedRemaining = Duration(minutes: validDuration);
      }
    });
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted) return;
      if (_remaining == Duration.zero) {
        _completeSession();
      } else {
        setState(() {});
      }
    });
  }

  void _toggleTimer() {
    if (_running) {
      _pausedRemaining = _remaining;
      _endTime = null;
      _ticker?.cancel();
      _ticker = null;
      setState(() {});
      return;
    }

    final startFrom = _pausedRemaining == Duration.zero
        ? Duration(minutes: _durationMinutes)
        : _pausedRemaining;
    _endTime = DateTime.now().add(startFrom);
    _startTicker();
    setState(() {});
  }

  Future<void> _completeSession() async {
    _ticker?.cancel();
    _ticker = null;
    final completedMinutes = _durationMinutes;

    setState(() {
      _endTime = null;
      _pausedRemaining = Duration(minutes: completedMinutes);
      _stats = _stats.copyWith(
        sessions: _stats.sessions + 1,
        focusMinutes: _stats.focusMinutes + completedMinutes,
      );
    });

    await _storage.saveStats(_stats);
    if (!mounted || _completionDialogOpen) return;

    _completionDialogOpen = true;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Session complete!'),
        content: Text('You focused for $completedMinutes minutes. Take a short break.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Nice work'),
          ),
        ],
      ),
    );
    _completionDialogOpen = false;
  }

  void _resetTimer() {
    _ticker?.cancel();
    _ticker = null;
    setState(() {
      _endTime = null;
      _pausedRemaining = Duration(minutes: _durationMinutes);
    });
  }

  void _chooseDuration(int minutes) {
    _ticker?.cancel();
    _ticker = null;
    setState(() {
      _durationMinutes = minutes;
      _endTime = null;
      _pausedRemaining = Duration(minutes: minutes);
    });
    _storage.saveDurationMinutes(minutes);
  }

  void _addTask() {
    final value = _taskController.text.trim();
    if (value.isEmpty) return;
    final task = FocusTask(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      title: value,
    );
    setState(() {
      _tasks = [..._tasks, task];
      _taskController.clear();
    });
    _storage.saveTasks(_tasks);
  }

  void _toggleTask(String id, bool done) {
    setState(() {
      _tasks = [
        for (final t in _tasks)
          if (t.id == id) t.copyWith(done: done) else t,
      ];
    });
    _storage.saveTasks(_tasks);
  }

  void _removeTask(String id) {
    setState(() {
      _tasks = _tasks.where((t) => t.id != id).toList();
    });
    _storage.saveTasks(_tasks);
  }

  void _clearCompletedTasks() {
    setState(() {
      _tasks = _tasks.where((t) => !t.done).toList();
    });
    _storage.saveTasks(_tasks);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    _taskController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final doneCount = _tasks.where((t) => t.done).length;
    final totalMinutes = _stats.focusMinutes;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1050),
            child: ListView(
              padding: const EdgeInsets.all(22),
              children: [
                const _HeaderBar(),
                const SizedBox(height: 28),
                const Text(
                  'Make today count.',
                  style: TextStyle(
                    fontSize: 31,
                    height: 1.1,
                    color: AppColors.ink,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -1,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'One thing at a time. You’ve got this.',
                  style: TextStyle(color: AppColors.muted, fontSize: 14),
                ),
                const SizedBox(height: 22),
                Row(
                  children: [
                    _StatCard(
                      label: 'FOCUS TIME',
                      value: '${totalMinutes ~/ 60}h ${totalMinutes % 60}m',
                      icon: Icons.bolt,
                      color: AppColors.violet,
                    ),
                    const SizedBox(width: 10),
                    _StatCard(
                      label: 'SESSIONS',
                      value: '${_stats.sessions}',
                      icon: Icons.track_changes,
                      color: AppColors.teal,
                    ),
                    const SizedBox(width: 10),
                    _StatCard(
                      label: 'TASKS DONE',
                      value: '$doneCount/${_tasks.length}',
                      icon: Icons.check_circle_outline,
                      color: AppColors.amber,
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final timerCard = _TimerCard(
                      clock: _clock,
                      progress: _progress,
                      running: _running,
                      selectedDuration: _durationMinutes,
                      durations: _durations,
                      onSelectDuration: _chooseDuration,
                      onToggle: _toggleTimer,
                      onReset: _resetTimer,
                    );
                    final tasksCard = _TasksCard(
                      tasks: _tasks,
                      doneCount: doneCount,
                      controller: _taskController,
                      onAdd: _addTask,
                      onToggle: _toggleTask,
                      onRemove: _removeTask,
                      onClearDone: doneCount > 0 ? _clearCompletedTasks : null,
                    );

                    if (constraints.maxWidth < 700) {
                      return Column(
                        children: [timerCard, const SizedBox(height: 18), tasksCard],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 6, child: timerCard),
                        const SizedBox(width: 18),
                        Expanded(flex: 5, child: tasksCard),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 22),
                const _ReminderBanner(),
                const SizedBox(height: 22),
                const Center(
                  child: Text(
                    'SMALL STEPS. DEEP WORK. BIG RESULTS.',
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: 10,
                      letterSpacing: 2,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HeaderBar extends StatelessWidget {
  const _HeaderBar();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF9184FF), AppColors.violet]),
            borderRadius: BorderRadius.circular(15),
          ),
          child: const Icon(Icons.bolt_rounded, color: Colors.white, size: 27),
        ),
        const SizedBox(width: 11),
        const Text(
          'FocusFlow',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.ink),
        ),
        const Spacer(),
        const Icon(Icons.wb_sunny_outlined, color: Color(0xFFF1A64B)),
        const SizedBox(width: 6),
        const Text(
          'Your focus space',
          style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink),
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 19),
            const SizedBox(height: 12),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.ink),
              ),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 9,
                  color: AppColors.muted,
                  letterSpacing: 1,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimerCard extends StatelessWidget {
  const _TimerCard({
    required this.clock,
    required this.progress,
    required this.running,
    required this.selectedDuration,
    required this.durations,
    required this.onSelectDuration,
    required this.onToggle,
    required this.onReset,
  });

  final String clock;
  final double progress;
  final bool running;
  final int selectedDuration;
  final List<int> durations;
  final ValueChanged<int> onSelectDuration;
  final VoidCallback onToggle;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF28284F), Color(0xFF181D39)],
        ),
        borderRadius: BorderRadius.circular(27),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.center_focus_strong_rounded, color: Color(0xFFB8B0FF), size: 19),
              SizedBox(width: 8),
              Text(
                'FOCUS TIMER',
                style: TextStyle(
                  color: Color(0xFFCBC8F3),
                  letterSpacing: 2,
                  fontWeight: FontWeight.w800,
                  fontSize: 11,
                ),
              ),
            ],
          ),
          const SizedBox(height: 25),
          Center(
            child: SizedBox(
              width: 205,
              height: 205,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox.expand(
                    child: CircularProgressIndicator(
                      value: 1,
                      strokeWidth: 7,
                      color: Colors.white.withValues(alpha: .08),
                    ),
                  ),
                  SizedBox.expand(
                    child: CircularProgressIndicator(
                      value: progress,
                      strokeWidth: 7,
                      strokeCap: StrokeCap.round,
                      backgroundColor: Colors.transparent,
                      color: AppColors.ringViolet,
                    ),
                  ),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        clock,
                        style: const TextStyle(
                          fontSize: 47,
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -2,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        running ? 'BREATHE. FOCUS.' : 'TIME FOR DEEP WORK',
                        style: const TextStyle(
                          color: Color(0xFFAAAACB),
                          fontSize: 9,
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          const Center(
            child: Text(
              'SESSION LENGTH',
              style: TextStyle(
                color: Color(0xFFAAAACB),
                fontSize: 10,
                letterSpacing: 1.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 11),
          Row(
            children: [
              for (var i = 0; i < durations.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: InkWell(
                    onTap: () => onSelectDuration(durations[i]),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        color: selectedDuration == durations[i]
                            ? AppColors.violetLight
                            : Colors.white.withValues(alpha: .07),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Center(
                        child: Text(
                          '${durations[i]}m',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: selectedDuration == durations[i]
                                ? FontWeight.w900
                                : FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 51,
                  child: FilledButton.icon(
                    onPressed: onToggle,
                    icon: Icon(running ? Icons.pause_rounded : Icons.play_arrow_rounded),
                    label: Text(running ? 'Pause session' : 'Start focusing'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.violetLight,
                      foregroundColor: Colors.white,
                      textStyle: const TextStyle(fontWeight: FontWeight.w800),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Tooltip(
                message: 'Reset timer',
                child: SizedBox(
                  height: 51,
                  width: 52,
                  child: OutlinedButton(
                    onPressed: onReset,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: BorderSide(color: Colors.white.withValues(alpha: .2)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                    child: const Icon(Icons.refresh_rounded),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TasksCard extends StatelessWidget {
  const _TasksCard({
    required this.tasks,
    required this.doneCount,
    required this.controller,
    required this.onAdd,
    required this.onToggle,
    required this.onRemove,
    required this.onClearDone,
  });

  final List<FocusTask> tasks;
  final int doneCount;
  final TextEditingController controller;
  final VoidCallback onAdd;
  final void Function(String id, bool done) onToggle;
  final ValueChanged<String> onRemove;
  final VoidCallback? onClearDone;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(21),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(27)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 39,
                height: 39,
                decoration: BoxDecoration(
                  color: const Color(0xFFEDEAFF),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(Icons.checklist_rounded, color: AppColors.violet),
              ),
              const SizedBox(width: 11),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Today’s tasks',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: AppColors.ink),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Keep your priorities close',
                      style: TextStyle(fontSize: 11, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              Text(
                '$doneCount/${tasks.length}',
                style: const TextStyle(color: AppColors.violet, fontWeight: FontWeight.w900),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  onSubmitted: (_) => onAdd(),
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    hintText: 'Add a task...',
                    filled: true,
                    fillColor: AppColors.canvas,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Tooltip(
                message: 'Add task',
                child: SizedBox(
                  height: 47,
                  width: 47,
                  child: FilledButton(
                    onPressed: onAdd,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.ink,
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Icon(Icons.add_rounded, color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (tasks.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 12),
              decoration: BoxDecoration(
                color: AppColors.canvas,
                borderRadius: BorderRadius.circular(17),
              ),
              child: const Column(
                children: [
                  Icon(Icons.spa_outlined, color: Color(0xFFA7A9C7), size: 27),
                  SizedBox(height: 9),
                  Text(
                    'A clear mind starts here',
                    style: TextStyle(color: AppColors.ink, fontWeight: FontWeight.w800, fontSize: 12),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Add one small thing to get moving.',
                    style: TextStyle(color: AppColors.muted, fontSize: 11),
                  ),
                ],
              ),
            )
          else
            for (final task in tasks)
              Container(
                key: ValueKey(task.id),
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.canvas,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Row(
                  children: [
                    Checkbox(
                      value: task.done,
                      activeColor: AppColors.violet,
                      onChanged: (v) => onToggle(task.id, v ?? false),
                    ),
                    Expanded(
                      child: InkWell(
                        onTap: () => onToggle(task.id, !task.done),
                        child: Text(
                          task.title,
                          style: TextStyle(
                            color: AppColors.ink,
                            fontSize: 12,
                            decoration: task.done ? TextDecoration.lineThrough : null,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Delete task',
                      onPressed: () => onRemove(task.id),
                      icon: const Icon(Icons.close_rounded, size: 17, color: Color(0xFFB2B6C5)),
                    ),
                  ],
                ),
              ),
          const SizedBox(height: 7),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Tip: pick your most important task first.',
                  style: TextStyle(color: AppColors.muted, fontSize: 10),
                ),
              ),
              if (onClearDone != null)
                TextButton(
                  onPressed: onClearDone,
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('Clear done', style: TextStyle(fontSize: 11)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReminderBanner extends StatelessWidget {
  const _ReminderBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        color: AppColors.reminderBg,
        borderRadius: BorderRadius.circular(22),
      ),
      child: const Row(
        children: [
          Icon(Icons.auto_awesome_rounded, color: AppColors.violet, size: 26),
          SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'A tiny reminder',
                  style: TextStyle(color: AppColors.ink, fontWeight: FontWeight.w900),
                ),
                SizedBox(height: 4),
                Text(
                  'Put your phone away, close extra tabs, and give one thing your full attention.',
                  style: TextStyle(color: Color(0xFF69678E), fontSize: 12, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
