// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Daniel-Pow
import 'package:flutter/material.dart';
import 'main.dart';

class Calendar extends StatefulWidget {
  const Calendar({super.key});
  @override
  State<Calendar> createState() => _Calendar();
}

class _Calendar extends State<Calendar> {
  DateTime day = DateUtils.dateOnly(DateTime.now());
  String iso(DateTime d) => d.toString().substring(0, 10);
  List<String> get log => p.getStringList('log') ?? [];
  List<String> get plans => p.getStringList('plans') ?? [];

  int seconds(String entry) {
    final t = entry.split('•').last.trim().split(':').map(int.tryParse).toList();
    return t.length == 3 ? (t[0] ?? 0) * 3600 + (t[1] ?? 0) * 60 + (t[2] ?? 0) : 0;
  }

  Future<void> add(bool plan) async {
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.now());
    if (t == null || !mounted) return;
    var v = plan ? 'Music Practice' : '30';
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
        title: Text(plan ? 'Plan Title' : 'Minutes Practised'),
        content: TextFormField(initialValue: v, keyboardType: plan ? null : TextInputType.number, onChanged: (x) => v = x),
        actions: [TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save'))]));
    if (ok != true) return;
    final when = '${iso(day)} ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    final entry = '$when  •  ${plan ? v : dur((int.tryParse(v) ?? 0) * 60)}';
    await p.setStringList(plan ? 'plans' : 'log', [entry, ...(plan ? plans : log)]..sort((a, b) => b.compareTo(a)));
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final first = DateTime(day.year, day.month), count = DateUtils.getDaysInMonth(day.year, day.month);
    final month = iso(day).substring(0, 7);
    final total = log.where((e) => e.startsWith(month)).fold(0, (a, e) => a + seconds(e));
    void go(int m) => setState(() => day = DateTime(day.year, day.month + m));
    return Scaffold(
      appBar: AppBar(title: const Text('Practice Calendar')),
      body: SafeArea(child: ListView(padding: const EdgeInsets.all(12), children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => go(-1)),
          Text('$month  •  ${dur(total)}', style: Theme.of(context).textTheme.titleMedium),
          IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => go(1)),
        ]),
        GridView.count(crossAxisCount: 7, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), children: [
          for (final w in ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su']) Center(child: Text(w)),
          for (var i = 1; i < first.weekday; i++) const SizedBox(),
          for (var n = 1; n <= count; n++) Builder(builder: (_) {
            final d = DateTime(day.year, day.month, n);
            final done = log.any((e) => e.startsWith(iso(d))), planned = plans.any((e) => e.startsWith(iso(d)));
            return InkWell(onTap: () => setState(() => day = d), child: Container(
                margin: const EdgeInsets.all(2),
                decoration: BoxDecoration(shape: BoxShape.circle, color: done ? c.primaryContainer : null,
                    border: d == day ? Border.all(color: c.primary, width: 2) : null),
                child: Center(child: Text(planned ? '$n •' : '$n'))));
          }),
        ]),
        Wrap(spacing: 8, children: [
          FilledButton(onPressed: () => add(true), child: const Text('Plan Practice')),
          OutlinedButton(onPressed: () => add(false), child: const Text('Add Record')),
        ]),
        for (final (key, items) in [('plans', plans), ('log', log)])
          for (final e in items.where((e) => e.startsWith(iso(day)))) ListTile(
              leading: Icon(key == 'log' ? Icons.check_circle : Icons.event), title: Text(e),
              trailing: IconButton(icon: const Icon(Icons.delete), onPressed: () async { await p.setStringList(key, items..remove(e)); setState(() {}); })),
      ])),
    );
  }
}
