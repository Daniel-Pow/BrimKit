// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Daniel-Pow
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'main.dart';

const audioExt = ['m4a', 'mp3', 'wav', 'ogg', 'flac'];
Future<Directory> dir() async => Directory('${(await getApplicationDocumentsDirectory()).path}/BrimKit').create(recursive: true);
String base(String s) => s.split(RegExp(r'[/\\]')).last;

bool _wants(String kind, String k) => switch (kind) {
      'audio' => k == 'playlists' || k.startsWith('pl_'),
      'score' => k == 'score' || k == 'tempo' || k == 'loop',
      'tracker' => k == 'log' || k == 'plans',
      _ => k != 'start' && k != 'end',
    };

Future<void> exportBackup(String kind) async {
  try {
    final zip = Archive();
    final data = utf8.encode(jsonEncode({for (final k in p.getKeys().where((k) => _wants(kind, k))) k: p.get(k)}));
    zip.addFile(ArchiveFile('data.json', data.length, data));
    if (kind == 'all' || kind == 'audio') {
      for (final f in (await dir()).listSync().whereType<File>()) {
        final b = await f.readAsBytes();
        zip.addFile(ArchiveFile('files/${base(f.path)}', b.length, b));
      }
    }
    final bytes = Uint8List.fromList(ZipEncoder().encode(zip)!);
    final path = await FilePicker.platform.saveFile(fileName: 'brimkit-$kind-${now()}.zip', bytes: bytes);
    if (path == null) return;
    if (!Platform.isAndroid) await File(path).writeAsBytes(bytes);
    toast('Backup Exported');
  } catch (e) { toast('Export Failed: $e'); }
}

Future<bool> importBackup() async {
  try {
    final r = await FilePicker.platform.pickFiles(type: FileType.any);
    if (r == null) return false;
    final zip = ZipDecoder().decodeBytes(await File(r.files.single.path!).readAsBytes());
    final json = zip.findFile('data.json');
    if (json == null) { toast('Not A BrimKit Backup'); return false; }
    final Map<String, dynamic> m = jsonDecode(utf8.decode(json.content as List<int>));
    for (final e in m.entries) {
      final v = e.value;
      if (v is bool) { await p.setBool(e.key, v); }
      else if (v is int) { await p.setInt(e.key, v); }
      else if (v is String) { await p.setString(e.key, v); }
      else if (v is List) {
        // Lists are merged so existing records are never lost.
        final l = {...?p.getStringList(e.key), ...v.cast<String>()}.toList();
        if (e.key == 'log') l.sort((a, b) => b.compareTo(a));
        await p.setStringList(e.key, l);
      }
    }
    final d = await dir();
    for (final f in zip.files.where((f) => f.isFile && f.name.startsWith('files/'))) {
      await File('${d.path}/${base(f.name)}').writeAsBytes(f.content as List<int>);
    }
    toast('Backup Imported');
    return true;
  } catch (e) { toast('Import Failed: $e'); return false; }
}

/// Reads a single-voice MusicXML file (.musicxml / .xml) into BrimKit notes.
Future<List<String>?> importScore() async {
  try {
    final r = await FilePicker.platform.pickFiles(type: FileType.any);
    if (r == null) return null;
    final x = await File(r.files.single.path!).readAsString();
    String? tag(String s, String t) => RegExp('<$t>([^<]*)</$t>').firstMatch(s)?.group(1);
    final out = <String>[];
    for (final m in RegExp(r'<note[ >].*?</note>', dotAll: true).allMatches(x)) {
      final n = m[0]!;
      if (n.contains('<chord')) continue;
      final beats = switch (tag(n, 'type')) { 'whole' => 4, 'half' => 2, _ => 1 };
      final step = tag(n, 'step');
      if (step == null) { out.add('-99:$beats'); continue; }
      final s = 'CDEFGAB'.indexOf(step) + 7 * (int.parse(tag(n, 'octave')!) - 4).clamp(0, 1);
      final a = int.tryParse(tag(n, 'alter') ?? '');
      out.add('$s:$beats${a == null ? '' : ':${a.clamp(-1, 1)}'}');
    }
    if (out.isEmpty) { toast('No Notes Found'); return null; }
    return out;
  } catch (_) { toast('Use An Uncompressed MusicXML File'); return null; }
}
