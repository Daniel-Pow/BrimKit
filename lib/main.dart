// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Daniel-Pow
import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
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
import 'backup.dart';
import 'calendar.dart';
import 'library.dart';
import 'metronome.dart';
import 'score.dart';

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
• record: BSD-3-Clause
• archive, file_picker: MIT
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
  int tab = 0, rev = 0;
  static const tabs = [('Home', Icons.home), ('Metro', Icons.timer), ('Tuner', Icons.tune), ('Audio', Icons.mic), ('Notes', Icons.chat), ('Score', Icons.music_note)];

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(centerTitle: true, title: Text(tab == 0 ? 'BrimKit' : tabs[tab].$1),
            actions: [IconButton(icon: const Icon(Icons.settings), onPressed: settings)]),
        body: SafeArea(key: ValueKey(rev), child: Padding(padding: const EdgeInsets.all(16), child: Center(child: switch (tab) {
          0 => const Home(), 1 => const Metro(), 2 => const Tuner(), 3 => const Audio(), 4 => const Notes(), _ => const Score(),
        }))),
        bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [const PlayingBar(), NavigationBar(selectedIndex: tab, onDestinationSelected: (i) => setState(() => tab = i),
            destinations: [for (final t in tabs) NavigationDestination(icon: Icon(t.$2), label: t.$1)])]),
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
            _ => [toggle('Loop Playback', 'loop')],
          },
          const Divider(),
          for (final (kind, label) in [
            if (tab == 0) ('tracker', 'Practice Tracker'),
            if (tab == 3) ('audio', 'Recordings & Playlists'),
            if (tab == 5) ('score', 'Score'),
            ('all', 'Everything'),
          ]) TextButton(onPressed: () => exportBackup(kind), child: Text('Export $label')),
          TextButton(onPressed: () async { if (await importBackup() && mounted) { setState(() => rev++); set(() {}); } }, child: const Text('Import Backup')),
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
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const Calendar()));
    if (mounted) setState(() {});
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
      OutlinedButton(onPressed: schedule, child: const Text('📅 Practice Calendar')),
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

