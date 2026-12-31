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
      'score' => k == 'score' || k == 'loop',
      'tracker' => k == 'log' || k == 'plans',
      _ => k != 'start' && k != 'end',
    };

Future<void> exportBackup(String kind) async {
  try {
    final zip = Archive();
    final data = utf8.encode(jsonEncode({for (final k in p.getKeys().where((k) => _wants(kind, k))) k: p.get(k)}));
    zip.addFile(ArchiveFile('data.json', data.length, data));
    if (kind != 'tracker') {
      final root = (await dir()).path;
      for (final f in Directory(root).listSync(recursive: true).whereType<File>()) {
        final rel = f.path.substring(root.length + 1).replaceAll('\\', '/');
        if (kind != 'all' && rel.startsWith('Scores/') != (kind == 'score')) continue;
        final b = await f.readAsBytes();
        zip.addFile(ArchiveFile('files/$rel', b.length, b));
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
      final rel = f.name.substring(6);
      if (rel.split(RegExp(r'[/\\]')).contains('..')) continue;
      final out = await File('${d.path}/$rel').create(recursive: true);
      await out.writeAsBytes(f.content as List<int>);
    }
    toast('Backup Imported');
    return true;
  } catch (e) { toast('Import Failed: $e'); return false; }
}

