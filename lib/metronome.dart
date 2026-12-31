// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Daniel-Pow
import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'audio.dart';
import 'main.dart';

class Track {
  Track([Map m = const {}]) : bpm = m['bpm'] ?? 100, sub = m['sub'] ?? 1, sound = m['sound'] ?? 0, vol = m['vol'] ?? 100,
        beats = List<int>.from(m['beats'] ?? [2, 1, 1, 1]), on = m['on'] ?? true;
  int bpm, sub, sound, vol, beat = -1;
  List<int> beats; // 0 mute, 1 normal, 2 accent
  bool on;
  Timer? timer;
  final player = AudioPlayer();
  Map toJson() => {'bpm': bpm, 'sub': sub, 'sound': sound, 'vol': vol, 'beats': beats, 'on': on};
}

class Engine extends ChangeNotifier {
  late final tracks = [for (final m in jsonDecode(p.getString('metro') ?? '[{}]')) Track(m)];
  int sel = 0;
  bool running = false;
  Track get cur => tracks[min(sel, tracks.length - 1)];
  void save() { p.setString('metro', jsonEncode(tracks)); notifyListeners(); }

  Future<void> start(Track t) async {
    t.timer?.cancel();
    t.beat = -1;
    if (!running || !t.on) return;
    final f = const [800.0, 1200.0, 500.0][t.sound];
    final s = [for (final x in [f * .75, f, f * 2]) DeviceFileSource(await tone(x, 60))];
    if (!running || !t.on || !tracks.contains(t)) return;
    t.timer?.cancel();
    final clock = Stopwatch()..start();
    var next = 0, n = 0;
    void hit() {
      final beat = n ~/ t.sub % t.beats.length, main = n % t.sub == 0, level = t.beats[beat];
      // Tempo trainer: raise the tempo every few bars.
      final every = geti('metro_bars', 0);
      if (every > 0 && n > 0 && n % (every * t.beats.length * t.sub) == 0) { t.bpm = min(300, t.bpm + geti('metro_inc', 5)); save(); }
      if (level > 0) t.player.stop().then((_) => t.player.play(s[main ? level : 0], volume: t.vol / 100 * (main ? 1 : .5)));
      if (main) { t.beat = beat; notifyListeners(); }
      n++;
      next += 60000000 ~/ (t.bpm * t.sub);
      t.timer = Timer(Duration(microseconds: max(0, next - clock.elapsedMicroseconds)), hit);
    }
    hit();
  }

  void toggle() { running = !running; for (final t in tracks) { start(t); } notifyListeners(); }
  void edit(void Function(Track) f) { f(cur); start(cur); save(); }
  void change(int d) => edit((t) => t.bpm = (t.bpm + d).clamp(30, 300));
  final taps = <int>[];
  void tap() {
    if (taps.isNotEmpty && now() - taps.last > 2000) taps.clear();
    taps.add(now());
    if (taps.length > 5) taps.removeAt(0);
    if (taps.length > 1) change((60000 * (taps.length - 1) / (taps.last - taps.first)).round() - cur.bpm);
  }
  void add() { tracks.add(Track(cur.toJson())); sel = tracks.length - 1; start(cur); save(); }
  void remove() { final t = cur; t.timer?.cancel(); t.player.dispose(); tracks.remove(t); sel = 0; save(); }
}

final metro = Engine();

class Metro extends StatefulWidget {
  const Metro({super.key});
  @override
  State<Metro> createState() => _Metro();
}

class _Metro extends State<Metro> {
  double acc = 0;
  Widget pick(String label, int value, Map<int, String> items, ValueChanged<int> f) => Row(mainAxisSize: MainAxisSize.min, children: [
        Text('$label '),
        DropdownButton<int>(value: value, items: [for (final e in items.entries) DropdownMenuItem(value: e.key, child: Text(e.value))], onChanged: (v) => f(v!)),
      ]);

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: metro, builder: (context, _) {
        final t = metro.cur, c = Theme.of(context).colorScheme;
        return ListView(children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragUpdate: (e) {
              acc += e.delta.dy;
              while (acc.abs() > 30) {
                final s = acc.sign.toInt();
                metro.change((getb('invert') ? s : -s) * geti('step', 1));
                acc -= s * 30;
              }
            },
            child: Padding(padding: const EdgeInsets.all(16), child: Text('${t.bpm} bpm', textAlign: TextAlign.center, style: Theme.of(context).textTheme.displayLarge)),
          ),
          Slider(value: t.bpm.toDouble(), min: 30, max: 300, onChanged: (v) => metro.change(v.round() - t.bpm)),
          Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
            for (var i = 0; i < t.beats.length; i++)
              GestureDetector(
                  onTap: () => metro.edit((t) => t.beats[i] = (t.beats[i] + 1) % 3),
                  child: CircleAvatar(backgroundColor: t.beat == i && metro.running ? c.tertiary : [c.surfaceContainerHighest, c.primaryContainer, c.primary][t.beats[i]], child: Text('${i + 1}'))),
          ]),
          Wrap(alignment: WrapAlignment.center, spacing: 16, children: [
            pick('Beats', t.beats.length, {for (var i = 1; i <= 16; i++) i: '$i'}, (v) => metro.edit((t) => t.beats = [for (var i = 0; i < v; i++) i == 0 ? 2 : 1])),
            pick('Split', t.sub, const {1: '1', 2: '2', 3: '3', 4: '4', 5: '5', 6: '6'}, (v) => metro.edit((t) => t.sub = v)),
            pick('Sound', t.sound, const {0: 'Classic', 1: 'High', 2: 'Low'}, (v) => metro.edit((t) => t.sound = v)),
            pick('Speed Up Every', geti('metro_bars', 0), const {0: 'Off', 1: '1 Bar', 2: '2 Bars', 4: '4 Bars', 8: '8 Bars'}, (v) async { await p.setInt('metro_bars', v); setState(() {}); }),
            pick('By', geti('metro_inc', 5), const {1: '1', 2: '2', 5: '5', 10: '10'}, (v) async { await p.setInt('metro_inc', v); setState(() {}); }),
          ]),
          Slider(value: t.vol.toDouble(), max: 100, divisions: 20, label: 'Volume ${t.vol}%', onChanged: (v) => metro.edit((t) => t.vol = v.round())),
          Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
            FilledButton(onPressed: metro.toggle, child: Text(metro.running ? 'Stop' : 'Start')),
            OutlinedButton(onPressed: metro.tap, child: const Text('Tap Tempo')),
            OutlinedButton(onPressed: metro.add, child: const Text('Add Track')),
            if (metro.tracks.length > 1) OutlinedButton(onPressed: metro.remove, child: const Text('Remove Track')),
          ]),
          for (final (i, x) in metro.tracks.indexed)
            ListTile(selected: x == t, title: Text('Track ${i + 1}: ${x.bpm} bpm'), onTap: () { metro.sel = i; metro.save(); },
                leading: Checkbox(value: x.on, onChanged: (v) { x.on = v!; metro.start(x); metro.save(); })),
        ]);
      });
}
