// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Daniel-Pow
package org.danielpow.brimkit
import android.media.*
import kotlin.math.*

const val SR = 44100
fun tone(freq: Double, ms: Int, piano: Boolean = false): AudioTrack {
  val n = SR * ms / 1000
  val pcm = ShortArray(n) { i ->
    val t = i.toDouble() / SR
    val w = 2 * PI * freq * t
    val s = if (piano) (sin(w) + .5 * sin(2 * w) + .25 * sin(3 * w)) / 1.75 * exp(-3 * t) else sin(w) * exp(-60 * t)
    val fade = min(1.0, min(i / 200.0, (n - i) / 400.0))
    (s * fade * 28000).toInt().toShort()
  }
  return AudioTrack.Builder()
    .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).build())
    .setAudioFormat(AudioFormat.Builder().setSampleRate(SR).setEncoding(AudioFormat.ENCODING_PCM_16BIT).setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build())
    .setTransferMode(AudioTrack.MODE_STATIC).setBufferSizeInBytes(n * 2).build().also { it.write(pcm, 0, n) }
}

fun pitch(b: ShortArray): Double? {
  if (sqrt(b.sumOf { it.toDouble() * it } / b.size) < 300) return null
  val lo = SR / 1500; val hi = SR / 50
  val c = DoubleArray(hi + 2)
  for (l in lo..hi + 1) {
    var x = 0.0; var a = 0.0; var d = 0.0
    for (i in 0 until b.size - l) { val p = b[i].toDouble(); val q = b[i + l].toDouble(); x += p * q; a += p * p; d += q * q }
    c[l] = x / sqrt(a * d + 1)
  }
  val best = (lo..hi).maxOf { c[it] }
  if (best < .6) return null
  val l = (lo + 1..hi).firstOrNull { c[it] > best * .9 && c[it] >= c[it - 1] && c[it] >= c[it + 1] } ?: return null
  val den = c[l - 1] - 2 * c[l] + c[l + 1]
  return SR / (l + if (den == 0.0) 0.0 else .5 * (c[l - 1] - c[l + 1]) / den)
}
