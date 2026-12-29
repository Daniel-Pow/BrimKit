// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Daniel-Pow
import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:android_intent_plus/android_intent.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'audio.dart';

late SharedPreferences p;
final messenger = GlobalKey<ScaffoldMessengerState>();
void toast(String s) => messenger.currentState?.showSnackBar(SnackBar(content: Text(s)));
int geti(String k, int d) => p.getInt(k) ?? d;
bool getb(String k) => p.getBool(k) ?? false;
int now() => DateTime.now().millisecondsSinceEpoch;
String dur(int s) => [s ~/ 3600, s ~/ 60 % 60, s % 60].map((v) => '$v'.padLeft(2, '0')).join(':');

const credits = '''
In the app
• Flutter and Dart: BSD-3-Clause
• shared_preferences, path_provider, file_selector, url_launcher: BSD-3-Clause
• record, android_intent_plus: BSD-3-Clause
• audioplayers: MIT
• dynamic_color: Apache-2.0
• Material Icons: Apache-2.0
• Android Jetpack (AndroidX, Android builds only; used by Flutter and plugins, not Jetpack Compose): Apache-2.0

Build tools
• Kotlin, Gradle, Android Gradle Plugin: Apache-2.0
• actions/checkout, actions/setup-java, actions/upload-artifact, subosito/flutter-action: MIT

Linux system dependencies (installed separately, under their own licences)
• GTK 3, GStreamer plugins, pulseaudio-utils, FFmpeg
''';

Future<void> main() async {
  LicenseRegistry.addLicense(() => Stream.value(const LicenseEntryWithLineBreaks(['Android Jetpack (AndroidX)'],
      'Copyright The Android Open Source Project\n\nLicensed under the Apache License, Version 2.0.\nhttps://www.apache.org/licenses/LICENSE-2.0')));
  WidgetsFlutterBinding.ensureInitialized();
  p = await SharedPreferences.getInstance();
  arm();
  runApp(DynamicColorBuilder(builder: (light, dark) => MaterialApp(
        title: 'BrimKit', scaffoldMessengerKey: messenger,
        theme: ThemeData(colorScheme: light ?? ColorScheme.fromSeed(seedColor: Colors.indigo)),
        darkTheme: ThemeData(colorScheme: dark ?? ColorScheme.fromSeed(seedColor: Colors.indigo, brightness: Brightness.dark)),
        home: const Shell())));
}

// Countdown lives outside the pages so it survives tab changes.
Timer? alarm;
final beeper = AudioPlayer();
void arm() {
  alarm?.cancel();
  final end = geti('end', 0);
  if (end <= 0) return;
  alarm = Timer(Duration(milliseconds: max(0, end - now())), () async {
    p.remove('end');
    toast('Countdown Finished!');
    await beeper.play(DeviceFileSource(await tone(880, 1500, piano: true)));
  });
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _Shell();
}

class _Shell extends State<Shell> {
  int tab = 0;
  static const tabs = [('Home', Icons.home), ('Metro', Icons.timer), ('Tuner', Icons.tune), ('Audio', Icons.mic), ('Notes', Icons.chat), ('Score', Icons.music_note)];

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(centerTitle: true, title: Text(tab == 0 ? 'BrimKit' : tabs[tab].$1),
            actions: [IconButton(icon: const Icon(Icons.settings), onPressed: settings)]),
        body: SafeArea(child: Padding(padding: const EdgeInsets.all(16), child: Center(child: switch (tab) {
          0 => const Home(), 1 => const Metro(), 2 => const Tuner(), 3 => const Audio(), 4 => const Notes(), _ => const Score(),
        }))),
        bottomNavigationBar: NavigationBar(selectedIndex: tab, onDestinationSelected: (i) => setState(() => tab = i),
            destinations: [for (final t in tabs) NavigationDestination(icon: Icon(t.$2), label: t.$1)]),
      );

  Future<void> settings() async {
    await showDialog(context: context, builder: (c) => StatefulBuilder(builder: (c, set) {
      Widget num(String label, String k, int def, int step, int lo, int hi) => Row(children: [
            Expanded(child: Text('$label: ${geti(k, def)}')),
            for (final d in [-step, step])
              TextButton(onPressed: () async { await p.setInt(k, (geti(k, def) + d).clamp(lo, hi)); set(() {}); }, child: Text(d < 0 ? '−' : '+')),
          ]);
      Widget toggle(String label, String k) => SwitchListTile(title: Text(label), value: getb(k),
          onChanged: (v) async { await p.setBool(k, v); set(() {}); });
      return AlertDialog(
        title: Text('${tabs[tab].$1} Settings'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          ...switch (tab) {
            0 => [TextFormField(initialValue: p.getString('name') ?? 'User', decoration: const InputDecoration(labelText: 'User Name'), onChanged: (v) => p.setString('name', v))],
            1 => [toggle(getb('invert') ? 'Swipe Down = Faster' : 'Swipe Down = Slower', 'invert'), num('BPM Per Swipe Step', 'step', 1, 1, 1, 10)],
            2 => [num('A4 (Hz)', 'a4', 440, 1, 415, 466)],
            3 => [const Text('Recordings are stored inside the app’s documents folder.')],
            4 => [num('Text Size', 'size', 16, 2, 12, 30)],
            _ => [num('Tempo', 'tempo', 90, 5, 40, 220), toggle('Loop Playback', 'loop')],
          },
          const Divider(),
          const Text('BrimKit 2.0.0\nAll-In-One Music Practice App\nCopyright © 2026 Daniel-Pow\nLicense: AGPL-3.0-or-later\nProvided without any warranty.'),
          TextButton(onPressed: () => launchUrl(Uri.parse('https://github.com/Daniel-Pow/BrimKit')), child: const Text('Source Code')),
          TextButton(onPressed: () => launchUrl(Uri.parse('https://www.gnu.org/licenses/agpl-3.0.html')), child: const Text('View License')),
          TextButton(child: const Text('Third-Party Sources'), onPressed: () => showDialog(context: c, builder: (d) => AlertDialog(
              title: const Text('Third-Party Sources'), content: const SingleChildScrollView(child: Text(credits)),
              actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Close'))]))),
          TextButton(onPressed: () => showLicensePage(context: c), child: const Text('Third-Party Licenses')),
        ])),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Done'))],
      );
    }));
    if (mounted) setState(() {});
  }
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _Home();
}

class _Home extends State<Home> {
  late final Timer tick = Timer.periodic(const Duration(milliseconds: 500), (_) => setState(() {}));
  @override
  void initState() { super.initState(); tick.isActive; }
  @override
  void dispose() { tick.cancel(); super.dispose(); }

  Future<void> stop() async {
    final t = dur((now() - geti('start', 0)) ~/ 1000);
    final when = DateTime.now().toString().substring(0, 16);
    await p.setStringList('log', ['$when  •  $t', ...?p.getStringList('log')]);
    await p.remove('start');
    if (!mounted) return;
    showDialog(context: context, builder: (c) => AlertDialog(content: Text('Well Done! You\'ve Practiced $t!'),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))]));
  }

  Future<void> schedule() async {
    final d = await showDatePicker(context: context, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 730)));
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.now());
    if (t == null) return;
    final from = DateTime(d.year, d.month, d.day, t.hour, t.minute), to = from.add(const Duration(minutes: 30));
    try {
      if (Platform.isAndroid) {
        await AndroidIntent(action: 'android.intent.action.INSERT', data: 'content://com.android.calendar/events',
            arguments: {'title': 'Music Practice', 'beginTime': from.millisecondsSinceEpoch, 'endTime': to.millisecondsSinceEpoch}).launch();
      } else {
        String z(DateTime x) => '${x.toUtc().toIso8601String().replaceAll(RegExp(r'[-:]'), '').split('.').first}Z';
        final f = File('${(await getTemporaryDirectory()).path}/practice.ics');
        await f.writeAsString(['BEGIN:VCALENDAR', 'VERSION:2.0', 'PRODID:-//BrimKit//EN', 'BEGIN:VEVENT', 'UID:${now()}@brimkit',
          'DTSTAMP:${z(DateTime.now())}', 'DTSTART:${z(from)}', 'DTEND:${z(to)}', 'SUMMARY:Music Practice', 'END:VEVENT', 'END:VCALENDAR', ''].join('\r\n'));
        if (!await launchUrl(f.uri)) toast('No Calendar App Found');
      }
    } catch (_) { toast('No Calendar App Found'); }
  }

  @override
  Widget build(BuildContext context) {
    final start = geti('start', 0), end = geti('end', 0), mins = geti('min', 15), s = Theme.of(context).textTheme;
    return Column(spacing: 12, children: [
      Text('Hello, ${p.getString('name') ?? 'User'}, Have You Practiced Today?', style: s.headlineSmall, textAlign: TextAlign.center),
      Text(dur(start > 0 ? (now() - start) ~/ 1000 : 0), style: s.displayMedium),
      Wrap(spacing: 8, children: [
        FilledButton(onPressed: start > 0 ? null : () => p.setInt('start', now()), child: const Text('Start Practice')),
        FilledButton.tonal(onPressed: start > 0 ? stop : null, child: const Text('Stop Practice')),
      ]),
      OutlinedButton(onPressed: schedule, child: const Text('📅 Schedule Practice')),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        if (end > 0) Text('⏳ ${dur((max(0, end - now()) + 999) ~/ 1000)}', style: s.headlineSmall)
        else ...[
          TextButton(onPressed: () => p.setInt('min', max(1, mins - 1)), child: const Text('−')),
          Text('$mins min'),
          TextButton(onPressed: () => p.setInt('min', min(180, mins + 1)), child: const Text('+')),
        ],
        OutlinedButton(onPressed: () async { await p.setInt('end', end > 0 ? 0 : now() + mins * 60000); arm(); }, child: Text(end > 0 ? 'Cancel' : 'Countdown')),
      ]),
      Expanded(child: ListView(children: [for (final l in p.getStringList('log') ?? <String>[]) Text(l)])),
    ]);
  }
}

class Track {
  Track(this.id, this.bpm);
  final int id;
  int bpm;
  bool on = true;
  Timer? timer;
  final player = AudioPlayer();
}

// Global so the metronome keeps running on other tabs.
class Engine extends ChangeNotifier {
  final tracks = [Track(0, 100)];
  int sel = 0, beat = 0;
  bool running = false;
  Track get cur => tracks.firstWhere((t) => t.id == sel);

  Future<void> start(Track t) async {
    t.timer?.cancel();
    if (!running || !t.on) return;
    final click = DeviceFileSource(await tone(800.0 + 300 * (t.id % 5), 60));
    if (!running || !t.on || !tracks.contains(t)) return;
    t.timer?.cancel();
    final clock = Stopwatch()..start();
    var next = 0;
    void hit() {
      t.player.stop().then((_) => t.player.play(click));
      if (t.id == sel) { beat++; notifyListeners(); }
      next += 60000000 ~/ t.bpm;
      t.timer = Timer(Duration(microseconds: max(0, next - clock.elapsedMicroseconds)), hit);
    }
    hit();
  }

  void toggle() {
    running = !running;
    for (final t in tracks) { t.timer?.cancel(); start(t); }
    notifyListeners();
  }

  void change(int d) { cur.bpm = (cur.bpm + d).clamp(30, 300); start(cur); notifyListeners(); }
  void add() { final t = Track(tracks.map((t) => t.id).reduce(max) + 1, cur.bpm); tracks.add(t); sel = t.id; start(t); notifyListeners(); }
  void remove(Track t) { t.timer?.cancel(); t.player.dispose(); tracks.remove(t); if (sel == t.id) sel = tracks.first.id; notifyListeners(); }
  void select(int id) { sel = id; notifyListeners(); }
  void enable(Track t, bool v) { t.on = v; t.timer?.cancel(); start(t); notifyListeners(); }
}

final metro = Engine();

class Metro extends StatefulWidget {
  const Metro({super.key});
  @override
  State<Metro> createState() => _Metro();
}

class _Metro extends State<Metro> {
  double acc = 0;
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: metro, builder: (context, _) => Column(spacing: 12, children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragUpdate: (e) {
            acc += e.delta.dy;
            while (acc.abs() > 30) {
              final s = acc.sign.toInt(), step = geti('step', 1);
              metro.change(getb('invert') ? s * step : -s * step);
              acc -= s * 30;
            }
          },
          child: SizedBox.square(dimension: 200, child: Stack(fit: StackFit.expand, children: [
            AnimatedRotation(turns: metro.beat / 4, duration: const Duration(milliseconds: 150),
                child: const CircularProgressIndicator(value: 5 / 6, strokeWidth: 12)),
            Center(child: Text('${metro.cur.bpm}\nbpm', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineLarge)),
          ])),
        ),
        Wrap(spacing: 8, children: [
          FilledButton(onPressed: metro.toggle, child: Text(metro.running ? 'Stop' : 'Start')),
          OutlinedButton(onPressed: metro.add, child: const Text('Add Track')),
        ]),
        Expanded(child: ListView(children: [
          for (final t in metro.tracks) Row(children: [
            Checkbox(value: t.on, onChanged: (v) => metro.enable(t, v!)),
            ChoiceChip(label: Text('Track ${t.id + 1}: ${t.bpm} bpm'), selected: metro.sel == t.id, onSelected: (_) => metro.select(t.id)),
            if (metro.tracks.length > 1) IconButton(icon: const Icon(Icons.close), onPressed: () => metro.remove(t)),
          ]),
        ])),
      ]));
}

class Tuner extends StatefulWidget {
  const Tuner({super.key});
  @override
  State<Tuner> createState() => _Tuner();
}

class _Tuner extends State<Tuner> {
  final rec = AudioRecorder();
  final buf = <int>[];
  StreamSubscription<Uint8List>? sub;
  double? hz;
  bool denied = false;

  @override
  void initState() { super.initState(); listen(); }

  Future<void> listen() async {
    try {
      if (!await rec.hasPermission()) { if (mounted) setState(() => denied = true); return; }
      final stream = await rec.startStream(const RecordConfig(encoder: AudioEncoder.pcm16bits, sampleRate: sr, numChannels: 1));
      if (!mounted) return;
      setState(() => denied = false);
      sub = stream.listen((data) {
        buf.addAll(data);
        if (buf.length < 8192) return;
        final block = Uint8List.fromList(buf.sublist(buf.length - 8192));
        buf.clear();
        final f = pitch(block.buffer.asInt16List());
        if (f != null && mounted) setState(() => hz = f);
      });
    } catch (_) { toast('Cannot Open Microphone'); }
  }

  @override
  void dispose() { sub?.cancel(); rec.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    if (denied) return FilledButton(onPressed: listen, child: const Text('Allow Microphone'));
    final f = hz;
    if (f == null) return const Text('Play A Note…');
    final m = 69 + 12 * log(f / geti('a4', 440)) / ln2, n = m.round(), cents = ((m - n) * 100).round();
    const names = ['C', 'C♯', 'D', 'D♯', 'E', 'F', 'F♯', 'G', 'G♯', 'A', 'A♯', 'B'];
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Text('${names[n % 12]}${n ~/ 12 - 1}', style: Theme.of(context).textTheme.displayLarge),
      Text('${f.toStringAsFixed(1)} Hz   ${cents >= 0 ? '+' : ''}$cents cents'),
      Slider(value: cents.clamp(-50, 50).toDouble(), min: -50, max: 50, onChanged: (_) {}),
      Text(cents.abs() <= 5 ? '✅ In Tune' : cents < 0 ? 'Tune Up ↑' : 'Tune Down ↓'),
    ]);
  }
}

class Audio extends StatefulWidget {
  const Audio({super.key});
  @override
  State<Audio> createState() => _Audio();
}

class _Audio extends State<Audio> {
  final rec = AudioRecorder();
  final player = AudioPlayer();
  bool recording = false;
  List<File> files = [];

  @override
  void initState() { super.initState(); load(); }
  @override
  void dispose() { rec.dispose(); player.dispose(); super.dispose(); }

  Future<Directory> dir() async => Directory('${(await getApplicationDocumentsDirectory()).path}/BrimKit').create(recursive: true);
  Future<void> load() async {
    final l = (await dir()).listSync().whereType<File>().where((f) => f.path.endsWith('.m4a')).toList();
    if (mounted) setState(() => files = l);
  }

  Future<void> play(String path) async {
    try { await player.stop(); await player.play(DeviceFileSource(path)); } catch (_) { toast('Cannot Play File'); }
  }

  Future<void> record() async {
    try {
      if (recording) {
        await rec.stop();
      } else {
        if (!await rec.hasPermission()) return;
        await player.stop();
        await rec.start(const RecordConfig(), path: '${(await dir()).path}/Rec_${now()}.m4a');
      }
      if (mounted) setState(() => recording = !recording);
      await load();
    } catch (_) { toast('Recording Failed'); }
  }

  @override
  Widget build(BuildContext context) => Column(spacing: 8, children: [
        FilledButton(onPressed: record, child: Text(recording ? '■ Stop Recording' : '● Record')),
        Wrap(spacing: 8, children: [
          OutlinedButton(child: const Text('Open Music'), onPressed: () async {
            final f = await openFile(acceptedTypeGroups: const [XTypeGroup(label: 'Audio', extensions: ['mp3', 'm4a', 'wav', 'ogg', 'flac'], mimeTypes: ['audio/*'], uniformTypeIdentifiers: ['public.audio'])]);
            if (f != null) play(f.path);
          }),
          TextButton(onPressed: player.stop, child: const Text('Stop Playing')),
        ]),
        Expanded(child: ListView(children: [
          for (final f in files) ListTile(title: Text(f.uri.pathSegments.last), trailing: Wrap(children: [
            IconButton(icon: const Icon(Icons.play_arrow), onPressed: () => play(f.path)),
            IconButton(icon: const Icon(Icons.delete), onPressed: () async { await player.stop(); await f.delete(); load(); }),
          ])),
        ])),
      ]);
}

class Notes extends StatefulWidget {
  const Notes({super.key});
  @override
  State<Notes> createState() => _Notes();
}

class _Notes extends State<Notes> {
  final input = TextEditingController();
  List<String> chats = p.getStringList('chats') ?? ['General'];
  late String chat = chats.first;
  List<String> get msgs => p.getStringList('n_$chat') ?? [];
  Future<void> save(List<String> l) async { await p.setStringList('n_$chat', l); setState(() {}); }
  @override
  void dispose() { input.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Column(children: [
        SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(spacing: 8, children: [
          for (final c in chats) ChoiceChip(label: Text(c), selected: c == chat, onSelected: (_) => setState(() => chat = c)),
          ActionChip(label: const Text('+ New (Type Name Below)'), onPressed: () async {
            final n = input.text.trim();
            if (n.isEmpty || chats.contains(n)) return;
            chats = [...chats, n]; chat = n; input.clear();
            await p.setStringList('chats', chats);
            setState(() {});
          }),
        ])),
        Expanded(child: ListView(reverse: true, children: [
          for (var i = msgs.length - 1; i >= 0; i--) Align(alignment: Alignment.centerRight, child: Card(
              color: Theme.of(context).colorScheme.primaryContainer,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(child: Padding(padding: const EdgeInsets.all(12), child: Text(msgs[i], style: TextStyle(fontSize: geti('size', 16).toDouble())))),
                IconButton(icon: const Icon(Icons.close), onPressed: () => save(msgs..removeAt(i))),
              ]))),
        ])),
        Row(children: [
          Expanded(child: TextField(controller: input)),
          TextButton(child: const Text('Send'), onPressed: () { if (input.text.trim().isNotEmpty) { save([...msgs, input.text.trim()]); input.clear(); } }),
        ]),
      ]);
}

class Score extends StatefulWidget {
  const Score({super.key});
  @override
  State<Score> createState() => _Score();
}

class _Score extends State<Score> {
  // note = step:beats[:accidental]; step 0 = C4, -99 = rest
  List<String> score = (p.getString('score') ?? '').split(',').where((e) => e.isNotEmpty).toList();
  final player = AudioPlayer();
  int beats = 1, playing = -1, run = 0;
  bool high = false;
  int? acc;

  @override
  void dispose() { run++; player.dispose(); super.dispose(); }
  void save(List<String> l) { setState(() => score = l); p.setString('score', l.join(',')); }

  Future<void> play() async {
    final me = ++run;
    do {
      for (var i = 0; i < score.length && me == run; i++) {
        final v = score[i].split(':').map(int.parse).toList();
        final ms = 60000 * v[1] ~/ geti('tempo', 90);
        setState(() => playing = i);
        await player.stop();
        if (v[0] >= 0) {
          final semi = const [0, 2, 4, 5, 7, 9, 11][v[0] % 7] + 12 * (v[0] ~/ 7) + (v.length > 2 ? v[2] : 0);
          final path = await tone(261.63 * pow(2, semi / 12), ms, piano: true);
          if (me != run) return;
          await player.play(DeviceFileSource(path));
        }
        await Future.delayed(Duration(milliseconds: ms));
        if (!mounted) return;
      }
    } while (me == run && getb('loop') && score.isNotEmpty);
    if (me == run) setState(() => playing = -1);
  }

  void stop() { run++; player.stop(); setState(() => playing = -1); }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    Widget btn(String t, VoidCallback f) => FilledButton.tonal(onPressed: f, child: Text(t));
    return SingleChildScrollView(child: Column(spacing: 8, children: [
      SingleChildScrollView(scrollDirection: Axis.horizontal, child: CustomPaint(
          size: Size(max(360, 48.0 * score.length + 48), 180), painter: Staff(score, playing, c.onSurface, c.primary))),
      Wrap(spacing: 6, children: [
        for (final (b, t) in const [(1, '♩'), (2, 'Half'), (4, 'Whole')]) ChoiceChip(label: Text(t), selected: beats == b, onSelected: (_) => setState(() => beats = b)),
        FilterChip(label: const Text('8va'), selected: high, onSelected: (v) => setState(() => high = v)),
        for (final (a, t) in const [(-1, '♭'), (0, '♮'), (1, '♯')]) FilterChip(label: Text(t), selected: acc == a, onSelected: (v) => setState(() => acc = v ? a : null)),
      ]),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (var i = 0; i < 7; i++) btn('CDEFGAB'[i], () => save([...score, '${i + (high ? 7 : 0)}:$beats${acc == null ? '' : ':$acc'}'])),
      ]),
      Wrap(spacing: 6, children: [
        btn('Rest', () => save([...score, '-99:$beats'])),
        btn('Undo', () { if (score.isNotEmpty) save(score.sublist(0, score.length - 1)); }),
        btn('Clear', () { stop(); save([]); }),
        FilledButton(onPressed: playing >= 0 ? stop : play, child: Text(playing >= 0 ? '■ Stop' : '▶ Play')),
      ]),
    ]));
  }
}

class Staff extends CustomPainter {
  Staff(this.score, this.playing, this.ink, this.hi);
  final List<String> score;
  final int playing;
  final Color ink, hi;

  @override
  void paint(Canvas canvas, Size size) {
    const g = 14.0, bottom = g * 8;
    Paint pen(Color c, [double w = 2]) => Paint()..color = c..strokeWidth = w..style = PaintingStyle.stroke;
    for (var i = 0; i < 5; i++) { canvas.drawLine(Offset(0, bottom - i * g), Offset(size.width, bottom - i * g), pen(ink)); }
    for (var i = 0; i < score.length; i++) {
      final v = score[i].split(':').map(int.parse).toList();
      final s = v[0], b = v[1], x = 48.0 * i + 36, c = i == playing ? hi : ink;
      if (s < 0) { canvas.drawRect(Rect.fromLTWH(x, bottom - 2 * g, g, g / 2 * b), Paint()..color = c); continue; }
      final y = bottom - (s - 2) * g / 2;
      if (s == 0 || s == 12) canvas.drawLine(Offset(x - g, y), Offset(x + g, y), pen(ink));
      if (v.length > 2) {
        final t = TextPainter(text: TextSpan(text: const ['♭', '♮', '♯'][v[2] + 1], style: TextStyle(color: c, fontSize: g * 1.6)), textDirection: TextDirection.ltr)..layout();
        t.paint(canvas, Offset(x - g * 1.8, y - t.height / 2));
      }
      canvas.drawOval(Rect.fromCenter(center: Offset(x, y), width: g * 1.3, height: g), b == 1 ? (Paint()..color = c) : pen(c));
      if (b < 4) canvas.drawLine(Offset(x + g * .65, y), Offset(x + g * .65, y - 3 * g), pen(c));
    }
  }

  @override
  bool shouldRepaint(Staff old) => true;
}
