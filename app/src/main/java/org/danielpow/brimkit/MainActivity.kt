// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Daniel-Pow
@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
package org.danielpow.brimkit

import android.Manifest
import android.app.*
import android.content.*
import android.media.*
import android.os.*
import android.provider.CalendarContract
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.compose.*
import androidx.activity.result.contract.ActivityResultContracts.*
import androidx.compose.animation.core.*
import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.*
import kotlinx.coroutines.*
import java.io.File
import java.util.*
import kotlin.math.*

class MainActivity : ComponentActivity() {
  override fun onCreate(s: Bundle?) {
    super.onCreate(s)
    setContent {
      val dark = isSystemInDarkTheme()
      val colors = if (Build.VERSION.SDK_INT >= 31) { if (dark) dynamicDarkColorScheme(this) else dynamicLightColorScheme(this) }
        else if (dark) darkColorScheme() else lightColorScheme()
      MaterialTheme(colors) { App() }
    }
  }
}

@Composable fun App() {
  val p = LocalContext.current.getSharedPreferences("brimkit", 0)
  var tab by remember { mutableIntStateOf(0) }
  var settings by remember { mutableStateOf(false) }
  var name by remember { mutableStateOf(p.getString("name", "User")!!) }
  var invert by remember { mutableStateOf(p.getBoolean("invert", false)) }
  var step by remember { mutableIntStateOf(p.getInt("step", 1)) }
  var a4 by remember { mutableIntStateOf(p.getInt("a4", 440)) }
  var noteSize by remember { mutableIntStateOf(p.getInt("size", 16)) }
  var tempo by remember { mutableIntStateOf(p.getInt("tempo", 90)) }
  var loop by remember { mutableStateOf(p.getBoolean("loop", false)) }
  val metro = remember { MetroState() }
  MetroEngine(metro)
  CountdownAlarm(p)
  val tabs = listOf("🏠" to "Home", "⏱" to "Metro", "🎯" to "Tuner", "🎙" to "Audio", "📝" to "Notes", "🎼" to "Score")
  Scaffold(
    topBar = { CenterAlignedTopAppBar(title = { Text(if (tab == 0) "BrimKit" else tabs[tab].second) },
      actions = { TextButton({ settings = true }) { Text("⚙", fontSize = 24.sp) } }) },
    bottomBar = { NavigationBar { tabs.forEachIndexed { i, t ->
      NavigationBarItem(tab == i, { tab = i }, { Text(t.first) }, label = { Text(t.second, maxLines = 1, fontSize = 11.sp) }) } } }
  ) { pad ->
    Column(Modifier.padding(pad).consumeWindowInsets(pad).imePadding().fillMaxSize().padding(16.dp), Arrangement.spacedBy(12.dp), Alignment.CenterHorizontally) {
      when (tab) { 0 -> Home(name, p); 1 -> Metro(metro, invert, step); 2 -> Tuner(a4); 3 -> Audio(); 4 -> Notes(p, noteSize); else -> Score(p, tempo, loop) }
    }
  }
  if (settings) AlertDialog({ settings = false }, confirmButton = { TextButton({ settings = false }) { Text("Done") } },
    title = { Text("${tabs[tab].second} Settings") }, text = { Column(Modifier.verticalScroll(rememberScrollState())) {
      when (tab) {
        0 -> OutlinedTextField(name, { name = it; p.edit().putString("name", it).apply() }, label = { Text("User Name") })
        1 -> { Toggle(if (invert) "Swipe Down = Faster" else "Swipe Down = Slower", invert) { invert = it; p.edit().putBoolean("invert", it).apply() }
          Num("BPM Per Swipe Step", step, 1, 1..10) { step = it; p.edit().putInt("step", it).apply() } }
        2 -> Num("A4 (Hz)", a4, 1, 415..466) { a4 = it; p.edit().putInt("a4", it).apply() }
        3 -> Text("Recordings are stored privately inside the app.")
        4 -> Num("Text Size", noteSize, 2, 12..30) { noteSize = it; p.edit().putInt("size", it).apply() }
        else -> { Num("Tempo", tempo, 5, 40..220) { tempo = it; p.edit().putInt("tempo", it).apply() }
          Toggle("Loop Playback", loop) { loop = it; p.edit().putBoolean("loop", it).apply() } }
      }
      About()
    } })
}

@Composable fun About() {
  val uri = LocalUriHandler.current
  HorizontalDivider(Modifier.padding(vertical = 12.dp))
  Text("About This App", style = MaterialTheme.typography.titleMedium)
  Text("Copyright (c) 2026 Daniel Pow")
  Text("This program is free software: you can redistribute it and/or modify it under the terms of the GNU Affero General Public License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any later version.", Modifier.padding(top = 8.dp))
  Text("Source code: GitHub Daniel-Pow/BrimKit:", Modifier.padding(top = 8.dp))
  TextButton({ runCatching { uri.openUri("https://github.com/Daniel-Pow/BrimKit") } }) { Text("https://github.com/Daniel-Pow/BrimKit") }
  Text("Open Source Libraries:", style = MaterialTheme.typography.titleSmall)
  Text("This app uses Android Jetpack (AndroidX) libraries by The Android Open Source Project, licensed under the Apache License, Version 2.0.")
}

@Composable fun Toggle(t: String, v: Boolean, f: (Boolean) -> Unit) = Row(verticalAlignment = Alignment.CenterVertically) { Text(t, Modifier.weight(1f)); Switch(v, f) }
@Composable fun Num(t: String, v: Int, d: Int, r: IntRange, f: (Int) -> Unit) = Row(verticalAlignment = Alignment.CenterVertically) {
  Text("$t: $v", Modifier.weight(1f)); TextButton({ f((v - d).coerceIn(r)) }) { Text("−") }; TextButton({ f((v + d).coerceIn(r)) }) { Text("+") }
}
fun dur(s: Long) = "%02d:%02d:%02d".format(s / 3600, s / 60 % 60, s % 60)

@Composable fun Home(name: String, p: SharedPreferences) {
  val ctx = LocalContext.current
  var start by remember { mutableLongStateOf(p.getLong("start", 0)) }
  var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
  var done by remember { mutableStateOf<String?>(null) }
  var log by remember { mutableStateOf(p.getString("log", "")!!) }
  LaunchedEffect(start) { while (start > 0) { now = System.currentTimeMillis(); delay(500) } }
  Text("Hello, $name, Have You Practiced Today?", style = MaterialTheme.typography.headlineSmall, textAlign = TextAlign.Center)
  Text(dur(if (start > 0) max(0, now - start) / 1000 else 0), style = MaterialTheme.typography.displayMedium)
  Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
    Button({ start = System.currentTimeMillis(); now = start; p.edit().putLong("start", start).apply() }, enabled = start == 0L) { Text("Start Practice") }
    FilledTonalButton({
      val t = dur((System.currentTimeMillis() - start) / 1000)
      done = t; start = 0
      log = "${java.text.DateFormat.getDateTimeInstance().format(Date())}  •  $t\n$log"
      p.edit().remove("start").putString("log", log).apply()
    }, enabled = start > 0) { Text("Stop Practice") }
  }
  OutlinedButton({
    val c = Calendar.getInstance()
    DatePickerDialog(ctx, { _, y, m, d ->
      TimePickerDialog(ctx, { _, h, min ->
        c.set(y, m, d, h, min, 0)
        runCatching { ctx.startActivity(Intent(Intent.ACTION_INSERT, CalendarContract.Events.CONTENT_URI)
          .putExtra(CalendarContract.Events.TITLE, "Music Practice")
          .putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, c.timeInMillis)
          .putExtra(CalendarContract.EXTRA_EVENT_END_TIME, c.timeInMillis + 1800000)) }
          .onFailure { Toast.makeText(ctx, "No Calendar App Found", Toast.LENGTH_SHORT).show() }
      }, c[Calendar.HOUR_OF_DAY], c[Calendar.MINUTE], true).show()
    }, c[Calendar.YEAR], c[Calendar.MONTH], c[Calendar.DAY_OF_MONTH]).show()
  }) { Text("📅 Schedule Practice") }
  Countdown(p)
  LazyColumn { items(log.lines().filter { it.isNotBlank() }) { Text(it) } }
  done?.let { AlertDialog({ done = null }, { TextButton({ done = null }) { Text("OK") } }, text = { Text("Well Done! You've Practiced $it!") }) }
}

val countEnd = mutableLongStateOf(-1L)

@Composable fun CountdownAlarm(p: SharedPreferences) {
  if (countEnd.longValue < 0) countEnd.longValue = p.getLong("end", 0)
  val end = countEnd.longValue
  val ctx = LocalContext.current
  LaunchedEffect(end) {
    if (end <= 0) return@LaunchedEffect
    delay(end - System.currentTimeMillis())
    countEnd.longValue = 0; p.edit().remove("end").apply()
    Toast.makeText(ctx, "Countdown Finished!", Toast.LENGTH_LONG).show()
    val beep = tone(880.0, 1500, true)
    try { beep.play(); delay(1600) } finally { beep.release() }
  }
}

@Composable fun Countdown(p: SharedPreferences) {
  var min by remember { mutableIntStateOf(p.getInt("min", 15)) }
  var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
  val end = countEnd.longValue
  LaunchedEffect(end) { while (end > 0) { now = System.currentTimeMillis(); delay(200) } }
  fun set(v: Long) { countEnd.longValue = v; p.edit().putLong("end", v).apply() }
  Row(verticalAlignment = Alignment.CenterVertically) {
    if (end > 0) Text("⏳ " + dur((max(0, end - now) + 999) / 1000), style = MaterialTheme.typography.headlineSmall)
    else {
      TextButton({ min = max(1, min - 1) }) { Text("−") }
      Text("$min min")
      TextButton({ min = minOf(180, min + 1) }) { Text("+") }
    }
    Spacer(Modifier.width(8.dp))
    OutlinedButton({ if (end > 0) set(0) else { p.edit().putInt("min", min).apply(); now = System.currentTimeMillis(); set(now + min * 60000L) } }) {
      Text(if (end > 0) "Cancel" else "Countdown") }
  }
}

data class Trk(val id: Int, val bpm: Int, val on: Boolean)

class MetroState {
  var tracks by mutableStateOf(listOf(Trk(0, 100, true)))
  var sel by mutableIntStateOf(0)
  var run by mutableStateOf(false)
  val angle = Animatable(0f)
}

@Composable fun MetroEngine(m: MetroState) {
  if (m.run) m.tracks.filter { it.on }.forEach { t -> key(t.id, t.bpm) {
    LaunchedEffect(Unit) {
      val click = tone(800.0 + 300 * (t.id % 5), 60)
      try {
        var next = SystemClock.elapsedRealtime()
        while (true) {
          click.stop(); click.reloadStaticData(); click.play()
          if (t.id == m.sel) launch { m.angle.animateTo(m.angle.value + 90f, tween(150)) }
          next += 60000L / t.bpm
          delay(next - SystemClock.elapsedRealtime())
        }
      } finally { click.release() }
    }
  } }
}

@Composable fun Metro(m: MetroState, invert: Boolean, step: Int) {
  var tracks by m::tracks
  var sel by m::sel
  var run by m::run
  val angle = m.angle
  fun change(d: Int) { tracks = tracks.map { if (it.id == sel) it.copy(bpm = (it.bpm + d).coerceIn(30, 300)) else it } }
  val cur = tracks.first { it.id == sel }
  val color = MaterialTheme.colorScheme.primary
  Box(Modifier.size(220.dp).pointerInput(sel, invert, step) {
    var acc = 0f
    detectVerticalDragGestures { _, dy -> acc += dy
      while (abs(acc) > 30) { val s = if (acc > 0) 1 else -1; change(if (invert) s * step else -s * step); acc -= s * 30 } }
  }, Alignment.Center) {
    Canvas(Modifier.fillMaxSize().rotate(angle.value)) { drawArc(color, 0f, 300f, false, style = Stroke(24f)) }
    Text("${cur.bpm}\nbpm", style = MaterialTheme.typography.headlineLarge, textAlign = TextAlign.Center)
  }
  Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
    Button({ run = !run }) { Text(if (run) "Stop" else "Start") }
    OutlinedButton({ val id = tracks.maxOf { it.id } + 1; tracks = tracks + Trk(id, cur.bpm, true); sel = id }) { Text("Add Track") }
  }
  LazyColumn { items(tracks, key = { it.id }) { t -> Row(verticalAlignment = Alignment.CenterVertically) {
    Checkbox(t.on, { v -> tracks = tracks.map { if (it.id == t.id) it.copy(on = v) else it } })
    FilterChip(sel == t.id, { sel = t.id }, { Text("Track ${t.id + 1}: ${t.bpm} bpm") })
    if (tracks.size > 1) TextButton({ tracks = tracks - t; if (sel == t.id) sel = tracks.first().id }) { Text("✕") }
  } } }
}

@Composable fun rememberMic(): Pair<Boolean, () -> Unit> {
  val ctx = LocalContext.current
  var ok by remember { mutableStateOf(ctx.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == 0) }
  val l = rememberLauncherForActivityResult(RequestPermission()) { ok = it }
  return ok to { l.launch(Manifest.permission.RECORD_AUDIO) }
}

@Composable fun Tuner(a4: Int) {
  val (ok, ask) = rememberMic()
  var hz by remember { mutableStateOf<Double?>(null) }
  if (!ok) { Button(ask) { Text("Allow Microphone") }; return }
  LaunchedEffect(Unit) { withContext(Dispatchers.Default) {
    val r = try { AudioRecord(MediaRecorder.AudioSource.MIC, SR, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT, 16384) } catch (e: SecurityException) { return@withContext }
    if (r.state != AudioRecord.STATE_INITIALIZED) { r.release(); return@withContext }
    val b = ShortArray(4096)
    try { r.startRecording(); while (isActive) { val n = r.read(b, 0, b.size); if (n == b.size) pitch(b)?.let { hz = it } } }
    finally { r.release() }
  } }
  val f = hz
  if (f == null) Text("Play A Note…") else {
    val m = 69 + 12 * log2(f / a4); val n = m.roundToInt(); val cents = ((m - n) * 100).roundToInt()
    Text(listOf("C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B")[n.mod(12)] + (n / 12 - 1), style = MaterialTheme.typography.displayLarge)
    Text("%.1f Hz   %+d cents".format(f, cents))
    Slider(cents.toFloat(), {}, valueRange = -50f..50f)
    Text(if (abs(cents) <= 5) "✅ In Tune" else if (cents < 0) "Tune Up ↑" else "Tune Down ↓")
  }
}

@Composable fun Audio() {
  val ctx = LocalContext.current
  val (ok, ask) = rememberMic()
  var rec by remember { mutableStateOf<MediaRecorder?>(null) }
  var player by remember { mutableStateOf<MediaPlayer?>(null) }
  var files by remember { mutableStateOf(ctx.filesDir.listFiles { f -> f.extension == "m4a" }!!.toList()) }
  fun stopPlay() { player?.release(); player = null }
  fun play(make: MediaPlayer.() -> Unit) { stopPlay(); val m = MediaPlayer()
    runCatching { m.make(); m.prepare(); m.start(); player = m }.onFailure { m.release(); Toast.makeText(ctx, "Cannot Play File", 0).show() } }
  fun stopRec() { rec?.let { runCatching { it.stop() }; it.release() }; rec = null; files = ctx.filesDir.listFiles { f -> f.extension == "m4a" }!!.toList() }
  DisposableEffect(Unit) { onDispose { rec?.let { runCatching { it.stop() }; it.release() }; player?.release() } }
  val pick = rememberLauncherForActivityResult(OpenDocument()) { u -> if (u != null) play { setDataSource(ctx, u) } }
  Button({
    if (!ok) ask() else if (rec != null) stopRec() else {
      stopPlay()
      @Suppress("DEPRECATION") val r = MediaRecorder()
      runCatching {
        r.setAudioSource(MediaRecorder.AudioSource.MIC); r.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
        r.setAudioEncoder(MediaRecorder.AudioEncoder.AAC); r.setAudioEncodingBitRate(128000); r.setAudioSamplingRate(SR)
        r.setOutputFile(File(ctx.filesDir, "Rec_${System.currentTimeMillis()}.m4a").path); r.prepare(); r.start(); rec = r
      }.onFailure { r.release() }
    }
  }) { Text(if (rec == null) "● Record" else "■ Stop Recording") }
  Row { OutlinedButton({ pick.launch(arrayOf("audio/*")) }) { Text("Open Music") }; TextButton({ stopPlay() }) { Text("Stop Playing") } }
  LazyColumn { items(files) { f -> Row(verticalAlignment = Alignment.CenterVertically) {
    Text(f.name, Modifier.weight(1f))
    TextButton({ play { setDataSource(f.path) } }) { Text("▶") }
    TextButton({ stopPlay(); f.delete(); files = files - f }) { Text("🗑") }
  } } }
}

@Composable fun ColumnScope.Notes(p: SharedPreferences, size: Int) {
  var chats by remember { mutableStateOf(p.getString("chats", "General")!!.split("\u001f")) }
  var chat by remember { mutableStateOf(chats.first()) }
  var msgs by remember(chat) { mutableStateOf(p.getString("n_$chat", "")!!.split("\u001f").filter { it.isNotEmpty() }) }
  var text by remember { mutableStateOf("") }
  fun save(l: List<String>) { msgs = l; p.edit().putString("n_$chat", l.joinToString("\u001f")).apply() }
  LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
    items(chats) { FilterChip(it == chat, { chat = it }, { Text(it) }) }
    item { AssistChip({ val n = text.trim(); if (n.isNotEmpty() && n !in chats) { chats = chats + n; chat = n; text = ""
      p.edit().putString("chats", chats.joinToString("\u001f")).apply() } }, { Text("+ New (Type Name Below)") }) }
  }
  Column(Modifier.fillMaxWidth().weight(1f)) {
    LazyColumn(Modifier.fillMaxWidth(), reverseLayout = true, horizontalAlignment = Alignment.End) {
      items(msgs.asReversed()) { m -> Surface(Modifier.padding(4.dp), RoundedCornerShape(16.dp), MaterialTheme.colorScheme.primaryContainer) {
        Row(verticalAlignment = Alignment.CenterVertically) { Text(m, Modifier.padding(12.dp).widthIn(max = 260.dp), fontSize = size.sp); TextButton({ save(msgs - m) }) { Text("✕") } }
      } }
    }
  }
  Row(verticalAlignment = Alignment.CenterVertically) {
    OutlinedTextField(text, { text = it.replace("\u001f", "") }, Modifier.weight(1f))
    TextButton({ if (text.isNotBlank()) { save(msgs + text.trim()); text = "" } }) { Text("Send") }
  }
}

@Composable fun Score(p: SharedPreferences, tempo: Int, loop: Boolean) {
  // note = step:beats ; step 0 = C4, -99 = rest
  var score by remember { mutableStateOf(p.getString("score", "")!!.split(",").filter { it.isNotEmpty() }) }
  var beats by remember { mutableIntStateOf(1) }
  var high by remember { mutableStateOf(false) }
  var acc by remember { mutableStateOf<Int?>(null) }
  var playing by remember { mutableIntStateOf(-1) }
  var on by remember { mutableStateOf(false) }
  fun save(l: List<String>) { score = l; p.edit().putString("score", l.joinToString(",")).apply() }
  fun freq(s: Int, a: Int) = 261.63 * 2.0.pow((listOf(0, 2, 4, 5, 7, 9, 11)[s % 7] + 12 * (s / 7) + a) / 12.0)
  if (on) LaunchedEffect(score, tempo, loop) {
    do {
      score.forEachIndexed { i, n ->
        val v = n.split(":").map { it.toInt() }
        val (s, b) = v
        val ms = 60000 * b / tempo
        playing = i
        val t = if (s >= 0) tone(freq(s, v.getOrElse(2) { 0 }), ms, true) else null
        try { t?.play(); delay(ms.toLong()) } finally { t?.release() }
      }
    } while (loop && score.isNotEmpty())
    on = false; playing = -1
  }
  val ink = MaterialTheme.colorScheme.onSurface; val hi = MaterialTheme.colorScheme.primary
  Box(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState())) {
    Canvas(Modifier.width(maxOf(360, 48 * score.size + 48).dp).height(180.dp)) {
      val g = 14.dp.toPx(); val bottom = g * 8
      for (i in 0..4) drawLine(ink, Offset(0f, bottom - i * g), Offset(size.width, bottom - i * g), 2f)
      score.forEachIndexed { i, n ->
        val v = n.split(":").map { it.toInt() }
        val (s, b) = v
        val x = 48.dp.toPx() * i + 36.dp.toPx(); val c = if (i == playing) hi else ink
        if (s < 0) drawRect(c, Offset(x, bottom - 2 * g), Size(g, g / 2 * b)) else {
          val y = bottom - (s - 2) * g / 2
          if (s == 0 || s == 12) drawLine(ink, Offset(x - g, y), Offset(x + g, y), 2f)
          v.getOrNull(2)?.let { a -> drawContext.canvas.nativeCanvas.drawText(listOf("♭", "♮", "♯")[a + 1], x - g * 1.7f, y + g * .5f,
            android.graphics.Paint().apply { color = c.toArgb(); textSize = g * 1.6f; isAntiAlias = true }) }
          val o = Offset(x - g * .65f, y - g / 2); val sz = Size(g * 1.3f, g)
          if (b == 1) drawOval(c, o, sz) else drawOval(c, o, sz, style = Stroke(5f))
          if (b < 4) drawLine(c, Offset(x + g * .65f, y), Offset(x + g * .65f, y - 3 * g), 3f)
        }
      }
    }
  }
  Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
    listOf(1 to "♩", 2 to "Half", 4 to "Whole").forEach { (b, t) -> FilterChip(beats == b, { beats = b }, { Text(t) }) }
    FilterChip(high, { high = !high }, { Text("8va") })
  }
  Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
    listOf(-1 to "♭", 0 to "♮", 1 to "♯").forEach { (a, t) -> FilterChip(acc == a, { acc = if (acc == a) null else a }, { Text(t) }) }
  }
  "CDEFGAB".toList().chunked(4).forEachIndexed { row, keys -> Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
    keys.forEachIndexed { i, k -> FilledTonalButton({
      val s = row * 4 + i + if (high) 7 else 0
      save(score + ("$s:$beats" + (acc?.let { ":$it" } ?: "")))
    }) { Text("$k") } }
  } }
  Row { TextButton({ save(score + "-99:$beats") }) { Text("Rest") }; TextButton({ save(score.dropLast(1)) }) { Text("Undo") }
    TextButton({ save(emptyList()) }) { Text("Clear") }; Button({ on = !on; if (!on) playing = -1 }) { Text(if (on) "■ Stop" else "▶ Play") } }
}
