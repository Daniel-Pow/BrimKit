// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Daniel-Pow
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:record/record.dart';
import 'backup.dart';
import 'folders.dart';
import 'main.dart';

final music = AudioPlayer();
final queue = ValueNotifier<(List<String>, int)>((<String>[], 0));
bool repeatOne = false;
bool _hooked = false;

Future<void> playAt(List<String> q, int i) async {
  if (q.isEmpty) return;
  if (!_hooked) {
    _hooked = true;
    music.onPlayerComplete.listen((_) => playAt(queue.value.$1, queue.value.$2 + (repeatOne ? 0 : 1)));
  }
  queue.value = (q, i % q.length);
  try { await music.stop(); await music.play(DeviceFileSource(q[i % q.length])); } catch (_) { toast('Cannot Play File'); }
}

class PlayingBar extends StatelessWidget {
  const PlayingBar({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(valueListenable: queue, builder: (context, v, _) {
        final (q, i) = v;
        if (q.isEmpty) return const SizedBox.shrink();
        return Material(elevation: 2, child: Column(mainAxisSize: MainAxisSize.min, children: [
          StreamBuilder(stream: music.onPositionChanged, builder: (_, pos) => FutureBuilder(future: music.getDuration(), builder: (_, len) {
                final max = (len.data?.inMilliseconds ?? 1).toDouble();
                final at = (pos.data?.inMilliseconds ?? 0).toDouble().clamp(0.0, max);
                return Row(children: [
                  Expanded(child: Slider(value: at, max: max, onChanged: (x) => music.seek(Duration(milliseconds: x.round())))),
                  Text('${dur(at ~/ 1000)} / ${dur(max ~/ 1000)}  '),
                ]);
              })),
          Row(children: [
            Expanded(child: Padding(padding: const EdgeInsets.only(left: 12), child: Text(base(q[i]), overflow: TextOverflow.ellipsis))),
            IconButton(icon: const Icon(Icons.skip_previous), onPressed: () => playAt(q, i - 1 + q.length)),
            StreamBuilder(stream: music.onPlayerStateChanged, builder: (_, s) {
              final on = (s.data ?? music.state) == PlayerState.playing;
              return IconButton(icon: Icon(on ? Icons.pause : Icons.play_arrow), onPressed: () => on ? music.pause() : music.resume());
            }),
            IconButton(icon: const Icon(Icons.skip_next), onPressed: () => playAt(q, i + 1)),
            StatefulBuilder(builder: (_, set) => IconButton(icon: Icon(repeatOne ? Icons.repeat_one : Icons.repeat), onPressed: () => set(() => repeatOne = !repeatOne))),
            IconButton(icon: const Icon(Icons.close), onPressed: () { music.stop(); queue.value = (<String>[], 0); }),
          ]),
        ]));
      });
}

class Audio extends StatefulWidget {
  const Audio({super.key});
  @override
  State<Audio> createState() => _Audio();
}

class _Audio extends State<Audio> {
  final rec = AudioRecorder();
  bool recording = false;
  List<String> files = [];
  String? list; // null = folder view
  String folder = '', root = '';
  String get here => folder.isEmpty ? root : '$root/$folder';

  @override
  void initState() { super.initState(); load(); }
  @override
  void dispose() { rec.dispose(); super.dispose(); }

  Future<void> load() async {
    root = (await dir()).path;
    final l = Directory(root).listSync(recursive: true).whereType<File>().map((f) => f.path).where((f) => audioExt.contains(f.split('.').last.toLowerCase())).toList()..sort();
    if (mounted) setState(() => files = l);
  }

  Future<void> record() async {
    try {
      if (recording) {
        await rec.stop();
      } else {
        if (!await rec.hasPermission()) return;
        await music.pause();
        await rec.start(const RecordConfig(), path: '$here/Rec_${now()}.m4a');
      }
      if (mounted) setState(() => recording = !recording);
      await load();
    } catch (_) { toast('Recording Failed'); }
  }

  Future<void> import() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.audio, allowMultiple: true);
    if (r == null) return;
    for (final f in r.files) { await File(f.path!).copy('$here/${f.name}'); }
    await load();
  }

  Future<void> menu(String action, String path) async {
    final name = base(path);
    if (action == 'delete') {
      await File(path).delete();
    } else if (action == 'rename') {
      final n = await ask(context, 'Rename', name);
      if (n == null || n.isEmpty || n == name) return;
      await File(path).rename('${File(path).parent.path}/${base(n)}');
      for (final pl in p.getStringList('playlists') ?? <String>[]) {
        await p.setStringList('pl_$pl', [for (final x in p.getStringList('pl_$pl') ?? <String>[]) x == name ? base(n) : x]);
      }
    } else if (action.startsWith('/')) {
      final to = '$root$action/$name';
      if (await File(to).exists()) return toast('Name Already Used');
      await File(path).rename(to);
    } else {
      final key = 'pl_$list';
      if (action == 'remove') {
        await p.setStringList(key, (p.getStringList(key) ?? [])..remove(name));
      } else {
        await p.setStringList('pl_${action.substring(1)}', {...?p.getStringList('pl_${action.substring(1)}'), name}.toList());
      }
    }
    await load();
  }

  @override
  Widget build(BuildContext context) {
    final lists = p.getStringList('playlists') ?? <String>[];
    final shown = list == null ? files.where((f) => File(f).parent.path == Directory(here).path).toList() : [for (final n in p.getStringList('pl_$list') ?? <String>[]) ...files.where((f) => base(f) == n)];
    return Column(spacing: 8, children: [
      Wrap(spacing: 8, children: [
        FilledButton(onPressed: record, child: Text(recording ? '■ Stop Recording' : '● Record')),
        OutlinedButton(onPressed: import, child: const Text('Import Audio')),
      ]),
      if (list == null && root.isNotEmpty) FolderBar(root, folder, (f) => setState(() => folder = f)),
      SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(spacing: 8, children: [
        ChoiceChip(label: const Text('Files'), selected: list == null, onSelected: (_) => setState(() => list = null)),
        for (final l in lists) ChoiceChip(label: Text(l), selected: list == l, onSelected: (_) => setState(() => list = l)),
        ActionChip(label: const Text('+ Playlist'), onPressed: () async {
          final n = await ask(context, 'New Playlist');
          if (n == null || n.isEmpty || lists.contains(n)) return;
          await p.setStringList('playlists', [...lists, n]);
          setState(() => list = n);
        }),
      ])),
      Expanded(child: ListView(children: [
        for (final (i, f) in shown.indexed) ListTile(title: Text(base(f)), onTap: () => playAt(shown, i),
            trailing: PopupMenuButton<String>(onSelected: (a) => menu(a, f), itemBuilder: (_) => [
              for (final l in lists) PopupMenuItem(value: '+$l', child: Text('Add To $l')),
              if (list != null) const PopupMenuItem(value: 'remove', child: Text('Remove From Playlist')),
              const PopupMenuItem(value: '/', child: Text('Move To Main')),
              for (final d in folders(root)) PopupMenuItem(value: '/$d', child: Text('Move To $d')),
              const PopupMenuItem(value: 'rename', child: Text('Rename')),
              const PopupMenuItem(value: 'delete', child: Text('Delete File')),
            ])),
      ])),
    ]);
  }
}
