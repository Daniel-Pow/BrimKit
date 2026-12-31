// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Daniel-Pow
import 'dart:io';
import 'package:flutter/material.dart';
import 'backup.dart';
import 'main.dart';

Future<String?> ask(BuildContext context, String title, [String text = '']) {
  var v = text;
  return showDialog<String>(context: context, builder: (c) => AlertDialog(title: Text(title),
      content: TextFormField(initialValue: text, autofocus: true, onChanged: (x) => v = x),
      actions: [TextButton(onPressed: () => Navigator.pop(c, v.trim()), child: const Text('OK'))]));
}

bool okName(String? n) => n != null && n.isNotEmpty && n != '.' && n != '..' && base(n) == n;
List<String> folders(String root) => Directory(root).listSync().whereType<Directory>().map((d) => base(d.path)).where((n) => n != 'Scores').toList()..sort();

/// Folder chips; '' is the top folder. Long press removes an empty folder.
class FolderBar extends StatelessWidget {
  const FolderBar(this.root, this.value, this.onChanged, {super.key});
  final String root, value;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(spacing: 8, children: [
        for (final f in ['', ...folders(root)])
          GestureDetector(
              onLongPress: f.isEmpty ? null : () async {
                try { await Directory('$root/$f').delete(); onChanged(''); } catch (_) { toast('Folder Is Not Empty'); }
              },
              child: ChoiceChip(avatar: const Icon(Icons.folder), label: Text(f.isEmpty ? 'Main' : f), selected: f == value, onSelected: (_) => onChanged(f))),
        ActionChip(label: const Text('+ Folder'), onPressed: () async {
          final n = await ask(context, 'New Folder');
          if (!okName(n) || n == 'Scores') return;
          await Directory('$root/$n').create();
          onChanged(n!);
        }),
      ]));
}
