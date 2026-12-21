import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const FocusFlowApp());

const violet = Color(0xFF7766F6);
const ink = Color(0xFF17213B);
const canvas = Color(0xFFF5F6FC);

class FocusFlowApp extends StatelessWidget {
  const FocusFlowApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'FocusFlow',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(useMaterial3: true, scaffoldBackgroundColor: canvas,
      colorScheme: ColorScheme.fromSeed(seedColor: violet)),
    home: const HomePage(),
  );
}

class FocusTask {
  FocusTask(this.title);
  final String title;
  bool done = false;
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int duration = 25, remaining = 25 * 60, focusMinutes = 0, sessions = 0;
  Timer? timer;
  bool running = false;
  final tasks = <FocusTask>[];
  final controller = TextEditingController();

  @override
  void initState() { super.initState(); _loadProgress(); }
  Future<void> _loadProgress() async {
    final p = await SharedPreferences.getInstance();
    if (mounted) setState(() => focusMinutes = p.getInt('focus_minutes') ?? 0);
  }
  Future<void> _saveProgress() async {
    final p = await SharedPreferences.getInstance();
    await p.setInt('focus_minutes', focusMinutes);
  }
  void _toggleTimer() {
    if (running) {
      timer?.cancel();
      setState(() => running = false);
      return;
    }
    setState(() => running = true);
    timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (remaining <= 1) {
        t.cancel();
        setState(() {
          remaining = 0; running = false; sessions++; focusMinutes += duration;
        });
        _saveProgress();
        if (mounted) showDialog<void>(context: context, builder: (c) => AlertDialog(
          title: const Text('Session complete! 🎉'),
          content: Text('You focused for $duration minutes. Take a little break!'),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Nice work'))],
        ));
      } else { setState(() => remaining--); }
    });
  }
  void _reset() {
    timer?.cancel();
    setState(() { running = false; remaining = duration * 60; });
  }
  void _chooseDuration(int m) {
    timer?.cancel();
    setState(() { duration = m; remaining = m * 60; running = false; });
  }
  void _addTask() {
    final value = controller.text.trim();
    if (value.isEmpty) return;
    setState(() { tasks.add(FocusTask(value)); controller.clear(); });
    FocusScope.of(context).unfocus();
  }
  String get clock => '${(remaining ~/ 60).toString().padLeft(2, '0')}:${(remaining % 60).toString().padLeft(2, '0')}';
  @override
  void dispose() { timer?.cancel(); controller.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final done = tasks.where((t) => t.done).length;
    return Scaffold(body: SafeArea(child: Center(child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1050),
      child: ListView(padding: const EdgeInsets.all(22), children: [
        Row(children: [
          Container(width: 44, height: 44, decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF9184FF), violet]),
            borderRadius: BorderRadius.circular(15)),
            child: const Icon(Icons.bolt_rounded, color: Colors.white, size: 27)),
          const SizedBox(width: 11),
          const Text('FocusFlow', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: ink)),
          const Spacer(),
          const Icon(Icons.wb_sunny_outlined, color: Color(0xFFF1A64B)),
          const SizedBox(width: 6),
          const Text('Your focus space', style: TextStyle(fontWeight: FontWeight.w700, color: ink)),
        ]),
        const SizedBox(height: 28),
        const Text('Make today count.', style: TextStyle(fontSize: 31, height: 1.1, color: ink, fontWeight: FontWeight.w900, letterSpacing: -1)),
        const SizedBox(height: 8),
        const Text('One thing at a time. You’ve got this.', style: TextStyle(color: Color(0xFF8992A8), fontSize: 14)),
        const SizedBox(height: 22),
        LayoutBuilder(builder: (context, c) {
          final stats = Row(children: [
            _stat('FOCUS TIME', '${focusMinutes ~/ 60}h ${focusMinutes % 60}m', Icons.bolt, violet),
            const SizedBox(width: 10),
            _stat('SESSIONS', '$sessions', Icons.track_changes, const Color(0xFF39B89A)),
            const SizedBox(width: 10),
            _stat('TASKS DONE', '$done/${tasks.length}', Icons.check_circle_outline, const Color(0xFFF0A44B)),
          ]);
          return stats;
        }),
        const SizedBox(height: 22),
        LayoutBuilder(builder: (context, c) => c.maxWidth < 700
          ? Column(children: [_timerCard(), const SizedBox(height: 18), _tasksCard()])
          : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(flex: 6, child: _timerCard()), const SizedBox(width: 18),
              Expanded(flex: 5, child: _tasksCard()),
            ])),
        const SizedBox(height: 22),
        Container(padding: const EdgeInsets.all(19), decoration: BoxDecoration(
          color: const Color(0xFFEAE8FF), borderRadius: BorderRadius.circular(22)),
          child: const Row(children: [
            Icon(Icons.auto_awesome_rounded, color: violet, size: 26),
            SizedBox(width: 13),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('A tiny reminder', style: TextStyle(color: ink, fontWeight: FontWeight.w900)),
              SizedBox(height: 4),
              Text('Put your phone away, close extra tabs, and give one thing your full attention.',
                style: TextStyle(color: Color(0xFF69678E), fontSize: 12, height: 1.4)),
            ])),
          ])),
        const SizedBox(height: 22),
        const Center(child: Text('SMALL STEPS. DEEP WORK. BIG RESULTS.',
          style: TextStyle(color: Color(0xFF8992A8), fontSize: 10, letterSpacing: 2, fontWeight: FontWeight.w800))),
      ]),
    ))));
  }

  Widget _stat(String label, String value, IconData icon, Color color) => Expanded(child: Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, color: color, size: 19), const SizedBox(height: 12),
      FittedBox(fit: BoxFit.scaleDown, child: Text(value,
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: ink))),
      const SizedBox(height: 4),
      FittedBox(fit: BoxFit.scaleDown, child: Text(label,
        style: const TextStyle(fontSize: 9, color: Color(0xFF8992A8), letterSpacing: 1, fontWeight: FontWeight.w800))),
    ]),
  ));

  Widget _timerCard() => Container(
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(gradient: const LinearGradient(
      begin: Alignment.topLeft, end: Alignment.bottomRight,
      colors: [Color(0xFF28284F), Color(0xFF181D39)]),
      borderRadius: BorderRadius.circular(27)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Row(children: [
        Icon(Icons.center_focus_strong_rounded, color: Color(0xFFB8B0FF), size: 19),
        SizedBox(width: 8),
        Text('FOCUS TIMER', style: TextStyle(color: Color(0xFFCBC8F3), letterSpacing: 2, fontWeight: FontWeight.w800, fontSize: 11)),
      ]),
      const SizedBox(height: 25),
      Center(child: SizedBox(width: 205, height: 205, child: Stack(alignment: Alignment.center, children: [
        SizedBox.expand(child: CircularProgressIndicator(value: 1, strokeWidth: 7, color: Colors.white.withValues(alpha: .08))),
        SizedBox.expand(child: CircularProgressIndicator(value: remaining / (duration * 60),
          strokeWidth: 7, strokeCap: StrokeCap.round, backgroundColor: Colors.transparent,
          color: const Color(0xFF9C91FF))),
        Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(clock, style: const TextStyle(fontSize: 47, color: Colors.white, fontWeight: FontWeight.w800, letterSpacing: -2)),
          const SizedBox(height: 4),
          Text(running ? 'BREATHE. FOCUS.' : 'TIME FOR DEEP WORK',
            style: const TextStyle(color: Color(0xFFAAAACB), fontSize: 9, letterSpacing: 1.2, fontWeight: FontWeight.w800)),
        ]),
      ]))),
      const SizedBox(height: 24),
      const Center(child: Text('SESSION LENGTH', style: TextStyle(color: Color(0xFFAAAACB), fontSize: 10, letterSpacing: 1.5, fontWeight: FontWeight.w800))),
      const SizedBox(height: 11),
      Row(children: [for (final m in [15, 25, 45, 60]) ...[
        if (m != 15) const SizedBox(width: 8),
        Expanded(child: InkWell(onTap: () => _chooseDuration(m), borderRadius: BorderRadius.circular(12),
          child: Container(padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(color: duration == m ? const Color(0xFF8B7DFF) : Colors.white.withValues(alpha: .07),
              borderRadius: BorderRadius.circular(12)),
            child: Center(child: Text('${m}m', style: TextStyle(color: Colors.white,
              fontWeight: duration == m ? FontWeight.w900 : FontWeight.w600)))))),
      ]]),
      const SizedBox(height: 22),
      Row(children: [
        Expanded(child: SizedBox(height: 51, child: FilledButton.icon(
          onPressed: _toggleTimer,
          icon: Icon(running ? Icons.pause_rounded : Icons.play_arrow_rounded),
          label: Text(running ? 'Pause session' : 'Start focusing'),
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF8B7DFF),
            foregroundColor: Colors.white, textStyle: const TextStyle(fontWeight: FontWeight.w800),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)))))),
        const SizedBox(width: 10),
        SizedBox(height: 51, width: 52, child: OutlinedButton(
          onPressed: _reset,
          style: OutlinedButton.styleFrom(foregroundColor: Colors.white,
            side: BorderSide(color: Colors.white.withValues(alpha: .2)),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
          child: const Icon(Icons.refresh_rounded))),
      ]),
    ]),
  );

  Widget _tasksCard() => Container(
    padding: const EdgeInsets.all(21),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(27)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Container(width: 39, height: 39, decoration: BoxDecoration(color: const Color(0xFFEDEAFF),
          borderRadius: BorderRadius.circular(13)), child: const Icon(Icons.checklist_rounded, color: violet)),
        const SizedBox(width: 11),
        const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Today’s tasks', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: ink)),
          SizedBox(height: 3), Text('Keep your priorities close', style: TextStyle(fontSize: 11, color: Color(0xFF8992A8))),
        ])),
        Text('${tasks.where((t) => t.done).length}/${tasks.length}',
          style: const TextStyle(color: violet, fontWeight: FontWeight.w900)),
      ]),
      const SizedBox(height: 20),
      Row(children: [
        Expanded(child: TextField(controller: controller, onSubmitted: (_) => _addTask(),
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(hintText: 'Add a task...', filled: true, fillColor: canvas,
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none)))),
        const SizedBox(width: 8),
        SizedBox(height: 47, width: 47, child: FilledButton(onPressed: _addTask,
          style: FilledButton.styleFrom(backgroundColor: ink, padding: EdgeInsets.zero,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
          child: const Icon(Icons.add_rounded, color: Colors.white))),
      ]),
      const SizedBox(height: 14),
      if (tasks.isEmpty) Container(width: double.infinity, padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 12),
        decoration: BoxDecoration(color: canvas, borderRadius: BorderRadius.circular(17)),
        child: const Column(children: [
          Icon(Icons.spa_outlined, color: Color(0xFFA7A9C7), size: 27), SizedBox(height: 9),
          Text('A clear mind starts here', style: TextStyle(color: ink, fontWeight: FontWeight.w800, fontSize: 12)),
          SizedBox(height: 4), Text('Add one small thing to get moving.', style: TextStyle(color: Color(0xFF8992A8), fontSize: 11)),
        ]))
      else ...tasks.asMap().entries.map((entry) {
        final index = entry.key, task = entry.value;
        return Container(margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(color: canvas, borderRadius: BorderRadius.circular(13)),
          child: Row(children: [
            Checkbox(value: task.done, activeColor: violet, onChanged: (v) => setState(() => task.done = v ?? false)),
            Expanded(child: Text(task.title, style: TextStyle(color: const Color(0xFF17213B), fontSize: 12,
              decoration: task.done ? TextDecoration.lineThrough : null))),
            IconButton(onPressed: () => setState(() => tasks.removeAt(index)),
              icon: const Icon(Icons.close_rounded, size: 17, color: Color(0xFFB2B6C5))),
          ]));
      }),
      const SizedBox(height: 7),
      const Text('Tip: pick your most important task first.',
        style: TextStyle(color: Color(0xFF8992A8), fontSize: 10)),
    ]),
  );
}
