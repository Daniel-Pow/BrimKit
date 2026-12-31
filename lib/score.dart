// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Daniel-Pow
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'audio.dart';
import 'backup.dart';
import 'folders.dart';
import 'main.dart';

// Event: {p: [midi] (empty = rest), d: length in 16ths, f: flat spelling} or {br: true}
typedef Ev = Map<String, dynamic>;
const lengths = {16: '1', 8: '1/2', 4: '1/4', 2: '1/8', 1: '1/16'};

class Score extends StatefulWidget {
  const Score({super.key});
  @override
  State<Score> createState() => _Score();
}

class _Score extends State<Score> {
  final player = AudioPlayer();
  String? root, file;
  String folder = '';
  List<Ev> ev = [];
  final history = <String>[];
  int tempo = 90, bar = 4, len = 4, cur = -1, playing = -1, run = 0;
  bool dot = false, chord = false, flat = false;

  @override
  void initState() { super.initState(); init(); }
  @override
  void dispose() { run++; player.dispose(); super.dispose(); }

  Future<void> init() async {
    root = (await Directory('${(await dir()).path}/Scores').create()).path;
    // Move the score from version 2.0 into a file.
    final old = p.getString('score') ?? '';
    if (old.isNotEmpty) {
      await File('$root/My Score.bks').writeAsString(jsonEncode({'ev': [
        for (final n in old.split(',').map((e) => e.split(':').map(int.parse).toList()))
          {'p': n[0] < 0 ? [] : [60 + const [0, 2, 4, 5, 7, 9, 11][n[0] % 7] + 12 * (n[0] ~/ 7) + (n.length > 2 ? n[2] : 0)], 'd': n[1] * 4}
      ]}));
      await p.remove('score');
    }
    if (mounted) setState(() {});
  }

  String get here => folder.isEmpty ? root! : '$root/$folder';

  void open(String path) {
    stop();
    try {
      final m = jsonDecode(File(path).readAsStringSync());
      setState(() { file = path; ev = List<Ev>.from(m['ev']); tempo = m['tempo'] ?? 90; bar = m['bar'] ?? 4; cur = ev.length - 1; history.clear(); });
    } catch (_) { toast('Cannot Open Score'); }
  }

  void write() => File(file!).writeAsStringSync(jsonEncode({'tempo': tempo, 'bar': bar, 'ev': ev}));
  void change(void Function() f) { stop(); history.add(jsonEncode(ev)); setState(f); write(); }
  void insert(Ev e) => change(() => ev.insert(++cur, e));

  Future<String> sound(Ev e) => notes(List<int>.from(e['p']), 15000 * (e['d'] as int) ~/ tempo);

  Future<void> key(int midi) async {
    if (chord && cur >= 0 && (ev[cur]['p'] as List?)?.isNotEmpty == true) {
      change(() => ev[cur] = {...ev[cur], 'p': <int>{...List<int>.from(ev[cur]['p']), midi}.toList()});
    } else {
      insert({'p': [midi], 'd': dot && len > 1 ? len * 3 ~/ 2 : len, 'f': flat});
    }
    await player.stop();
    await player.play(DeviceFileSource(await notes([midi], 700)));
  }

  Future<void> play() async {
    final me = ++run;
    final from = max(0, cur >= ev.length - 1 ? 0 : cur);
    setState(() => playing = from);
    final paths = [for (final e in ev) e['br'] == true ? '' : await sound(e)];
    var start = from;
    do {
      for (var i = start; i < ev.length && me == run; i++) {
        if (ev[i]['br'] == true) continue;
        setState(() => playing = i);
        await player.stop();
        if ((ev[i]['p'] as List).isNotEmpty) await player.play(DeviceFileSource(paths[i]));
        await Future.delayed(Duration(milliseconds: 15000 * (ev[i]['d'] as int) ~/ tempo));
        if (!mounted) return;
      }
      start = 0;
    } while (me == run && getb('loop'));
    if (me == run) setState(() => playing = -1);
  }

  void stop() { run++; player.stop(); if (mounted) setState(() => playing = -1); }

  Future<void> create([List<Ev>? from]) async {
    final n = await ask(context, 'Score Name');
    if (!okName(n)) return;
    final f = File('$here/$n.bks');
    if (f.existsSync()) return toast('Name Already Used');
    f.writeAsStringSync(jsonEncode({'ev': from ?? []}));
    open(f.path);
  }

  Future<void> import() async {
    try {
      final r = await FilePicker.platform.pickFiles(type: FileType.any);
      if (r == null || !mounted) return;
      final x = await File(r.files.single.path!).readAsString();
      String? tag(String s, String t) => RegExp('<$t>([^<]*)</$t>').firstMatch(s)?.group(1);
      final out = <Ev>[];
      for (final m in RegExp(r'<note[ >].*?</note>', dotAll: true).allMatches(x)) {
        final n = m[0]!, step = tag(n, 'step'), a = int.tryParse(tag(n, 'alter') ?? '') ?? 0;
        var d = const {'whole': 16, 'half': 8, 'eighth': 2, '16th': 1}[tag(n, 'type')] ?? 4;
        if (n.contains('<dot') && d > 1) d = d * 3 ~/ 2;
        final midi = step == null ? null : (12 * (int.parse(tag(n, 'octave')!) + 1) + const [9, 11, 0, 2, 4, 5, 7]['ABCDEFG'.indexOf(step)] + a).clamp(21, 108);
        if (n.contains('<chord') && out.isNotEmpty && midi != null) { (out.last['p'] as List).add(midi); continue; }
        out.add({'p': [if (midi != null) midi], 'd': d, 'f': a < 0});
      }
      if (out.isEmpty) return toast('No Notes Found');
      await create(out);
    } catch (_) { toast('Use An Uncompressed MusicXML File'); }
  }

  @override
  Widget build(BuildContext context) {
    if (root == null) return const CircularProgressIndicator();
    if (file == null) {
      final list = Directory(here).listSync().whereType<File>().where((f) => f.path.endsWith('.bks')).map((f) => f.path).toList()..sort();
      return Column(spacing: 8, children: [
        FolderBar(root!, folder, (f) => setState(() => folder = f)),
        Wrap(spacing: 8, children: [
          FilledButton(onPressed: create, child: const Text('New Score')),
          OutlinedButton(onPressed: import, child: const Text('Import MusicXML')),
        ]),
        Expanded(child: ListView(children: [
          for (final f in list) ListTile(leading: const Icon(Icons.music_note), title: Text(base(f).replaceAll('.bks', '')), onTap: () => open(f),
              trailing: PopupMenuButton<String>(onSelected: (a) async {
                if (a == '-') { File(f).deleteSync(); } else {
                  final to = a == '/' ? root! : '$root/${a.substring(1)}';
                  if (File('$to/${base(f)}').existsSync()) return toast('Name Already Used');
                  File(f).renameSync('$to/${base(f)}');
                }
                setState(() {});
              }, itemBuilder: (_) => [
                const PopupMenuItem(value: '/', child: Text('Move To Main')),
                for (final d in folders(root!)) PopupMenuItem(value: '/$d', child: Text('Move To $d')),
                const PopupMenuItem(value: '-', child: Text('Delete')),
              ])),
        ])),
      ]);
    }
    final c = Theme.of(context).colorScheme;
    Widget btn(IconData i, String tip, VoidCallback f) => IconButton.filledTonal(icon: Icon(i), tooltip: tip, onPressed: f);
    Widget drop(int v, Map<int, String> m, ValueChanged<int> f) => DropdownButton<int>(value: v, onChanged: (x) => f(x!),
        items: [for (final e in m.entries) DropdownMenuItem(value: e.key, child: Text(e.value))]);
    return Column(children: [
      Row(children: [
        IconButton(icon: const Icon(Icons.arrow_back), onPressed: () { stop(); setState(() => file = null); }),
        Expanded(child: Text(base(file!).replaceAll('.bks', ''), overflow: TextOverflow.ellipsis)),
        drop(bar, const {2: '2/4', 3: '3/4', 4: '4/4', 5: '5/4', 6: '6/4'}, (v) => change(() => bar = v)),
        btn(Icons.remove, 'Slower', () => change(() => tempo = max(40, tempo - 5))),
        Text('$tempo'),
        btn(Icons.add, 'Faster', () => change(() => tempo = min(240, tempo + 5))),
      ]),
      Expanded(child: LayoutBuilder(builder: (_, box) {
        final sheet = Sheet(ev, box.maxWidth, bar, playing >= 0 ? playing : cur, c.onSurface, c.primary);
        return SingleChildScrollView(child: GestureDetector(
            onTapUp: (d) { final i = sheet.hit(d.localPosition); if (i >= 0) setState(() => cur = i); },
            child: CustomPaint(size: Size(box.maxWidth, sheet.height), painter: sheet)));
      })),
      Wrap(spacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        drop(len, lengths, (v) => setState(() => len = v)),
        FilterChip(label: const Text('Dot'), selected: dot, onSelected: (v) => setState(() => dot = v)),
        FilterChip(label: const Text('Chord'), selected: chord, onSelected: (v) => setState(() => chord = v)),
        FilterChip(label: const Text('♭'), selected: flat, onSelected: (v) => setState(() => flat = v)),
        btn(Icons.pause, 'Rest', () => insert({'p': <int>[], 'd': len})),
        btn(Icons.keyboard_return, 'New Line', () => insert({'br': true})),
        btn(Icons.backspace, 'Delete', () { if (cur >= 0) change(() => ev.removeAt(cur--)); }),
        btn(Icons.undo, 'Undo', () {
          if (history.isEmpty) return;
          stop();
          setState(() { ev = List<Ev>.from(jsonDecode(history.removeLast())); cur = ev.length - 1; });
          write();
        }),
        btn(playing >= 0 ? Icons.stop : Icons.play_arrow, 'Play', playing >= 0 ? stop : play),
      ]),
      SizedBox(height: 110, child: Keys(key)),
    ]);
  }
}

/// 88-key piano, A0 to C8. Opens around middle C.
class Keys extends StatelessWidget {
  Keys(this.onKey, {super.key});
  final ValueChanged<int> onKey;
  final scroll = ScrollController(initialScrollOffset: 21 * 40, keepScrollOffset: true);
  static bool black(int m) => const [1, 3, 6, 8, 10].contains(m % 12);
  @override
  Widget build(BuildContext context) {
    final white = [for (var m = 21; m <= 108; m++) if (!black(m)) m];
    Widget k(int m, Color bg, double w, double h) => GestureDetector(onTap: () => onKey(m), child: Container(
        width: w, height: h, alignment: Alignment.bottomCenter,
        decoration: BoxDecoration(color: bg, border: Border.all(color: Colors.grey)),
        child: m % 12 == 0 ? Text('C${m ~/ 12 - 1}', style: const TextStyle(color: Colors.black, fontSize: 10)) : null));
    return SingleChildScrollView(controller: scroll, scrollDirection: Axis.horizontal, child: Stack(children: [
      Row(children: [for (final m in white) k(m, Colors.white, 40, 110)]),
      for (final (i, m) in white.indexed)
        if (m < 108 && black(m + 1)) Positioned(left: i * 40 + 27, child: k(m + 1, Colors.black, 26, 68)),
    ]));
  }
}

class Sheet extends CustomPainter {
  Sheet(this.ev, this.width, this.bar, this.mark, this.ink, this.hi) {
    var x = 70.0, line = 0, t = 0;
    for (final e in ev) {
      if (e['br'] != true && x > width - 24) { line++; x = 70; }
      pos.add(Offset(x, line.toDouble()));
      if (e['br'] == true) { line++; x = 70; continue; }
      t += e['d'] as int;
      final end = t >= bar * 4;
      if (end) { t = 0; bars.add(pos.length - 1); }
      x += 34 + (end ? 12 : 0);
      for (final m in e['p']) { high = max(high, step(m, e) ); low = min(low, step(m, e)); }
    }
    lines = line + 1;
  }
  final List<Ev> ev;
  final double width;
  final int bar, mark;
  final Color ink, hi;
  final pos = <Offset>[];
  final bars = <int>{};
  int lines = 1, high = 40, low = 16;
  static const h = 5.0;
  double get above => (high - 38) * h + 35;
  double get system => above + 120 + (18 - low) * h + 35;
  double get height => lines * system;
  static int step(int m, Ev e) {
    final s = 7 * (m ~/ 12 - 1) + const [0, 0, 1, 1, 2, 3, 3, 4, 4, 5, 5, 6][m % 12];
    return e['f'] == true && Keys.black(m) ? s + 1 : s;
  }
  int hit(Offset o) {
    for (var i = 0; i < pos.length; i++) {
      if (pos[i].dy == o.dy ~/ system && (pos[i].dx - o.dx).abs() < 18) return i;
    }
    return -1;
  }

  @override
  void paint(Canvas canvas, Size size) {
    Paint pen(Color c, [double w = 1.2]) => Paint()..color = c..strokeWidth = w..style = PaintingStyle.stroke;
    void text(String s, Offset o, double fs, [Color? c]) => (TextPainter(text: TextSpan(text: s, style: TextStyle(color: c ?? ink, fontSize: fs)), textDirection: TextDirection.ltr)..layout()).paint(canvas, o);
    for (var l = 0; l < lines; l++) {
      final top = l * system + above;
      for (var i = 0; i < 5; i++) {
        for (final y in [top + i * 10, top + 80 + i * 10]) { canvas.drawLine(Offset(0, y), Offset(width, y), pen(ink)); }
      }
      canvas.drawLine(Offset(1, top), Offset(1, top + 120), pen(ink, 2));
      text('𝄞', Offset(6, top - 8), 40);
      text('𝄢', Offset(6, top + 74), 34);
      if (l == 0) { for (final y in [top, top + 80]) { text('$bar\n4', Offset(38, y - 2), 18); } }
    }
    for (var i = 0; i < ev.length; i++) {
      final e = ev[i], x = pos[i].dx, top = pos[i].dy * system + above, c = i == mark ? hi : ink;
      if (i == mark) canvas.drawRect(Rect.fromLTWH(x - 14, top - 10, 28, 140), Paint()..color = hi.withAlpha(30));
      if (e['br'] == true) { text('↵', Offset(x - 6, top + 50), 16, c); continue; }
      var d = e['d'] as int;
      final dotted = d == 3 || d == 6 || d == 12 || d == 24;
      if (dotted) d = d * 2 ~/ 3;
      if (bars.contains(i)) canvas.drawLine(Offset(x + 23, top), Offset(x + 23, top + 120), pen(ink));
      final ms = List<int>.from(e['p']);
      if (ms.isEmpty) {
        if (d >= 8) { canvas.drawRect(Rect.fromLTWH(x - 6, top + (d == 16 ? 10 : 15), 12, 5), Paint()..color = c); }
        else { text(d == 4 ? '𝄽' : d == 2 ? '𝄾' : '𝄿', Offset(x - 6, top + 4), 30, c); }
      }
      for (final m in ms) {
        final s = step(m, e), treble = m >= 60, edge = treble ? 38 : 26;
        double at(int v) => top + (treble ? 0 : 80) + (edge - v) * h;
        for (var v = edge + 2; v <= s; v += 2) { canvas.drawLine(Offset(x - 10, at(v)), Offset(x + 10, at(v)), pen(ink)); }
        for (var v = edge - 10; v >= s; v -= 2) { canvas.drawLine(Offset(x - 10, at(v)), Offset(x + 10, at(v)), pen(ink)); }
        final y = at(s), up = s < edge - 4, sx = up ? x + 6 : x - 6, tip = y + (up ? -30 : 30);
        canvas.drawOval(Rect.fromCenter(center: Offset(x, y), width: 13, height: 9), d <= 4 ? (Paint()..color = c) : pen(c, 2));
        if (Keys.black(m)) text(e['f'] == true ? '♭' : '♯', Offset(x - 17, y - 10), 15, c);
        if (dotted) canvas.drawCircle(Offset(x + 12, y - 2), 2, Paint()..color = c);
        if (d < 16) canvas.drawLine(Offset(sx, y), Offset(sx, tip), pen(c));
        for (var f = 0; f < (d == 2 ? 1 : d == 1 ? 2 : 0); f++) {
          final fy = tip + (up ? 7 : -7) * f;
          canvas.drawLine(Offset(sx, fy), Offset(sx + 8, fy + (up ? 9 : -9)), pen(c, 2));
        }
      }
    }
  }

  @override
  bool shouldRepaint(Sheet old) => true;
}
