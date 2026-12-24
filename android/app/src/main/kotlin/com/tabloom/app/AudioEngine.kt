package com.tabloom.app

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import io.flutter.plugin.common.EventChannel
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.tanh

/**
 * Small on-device software guitar. Every note, strum, tap and metronome click
 * is synthesised locally into a streaming AudioTrack — no network or sampled
 * audio assets are involved.
 */
class AudioEngine(@Suppress("unused") private val context: Context) {
    companion object {
        private const val SR = 44100
        private const val TICKS_PER_QUARTER = 960.0
        private const val BLOCK = 512
    }

    private data class Ev(
        val tick: Int,
        val duration: Int,
        val kind: String,
        val midis: IntArray,
        val direction: String,
        val technique: String,
    )

    private data class Song(
        val bpm: Double,
        val totalTicks: Int,
        val ticksPerMeasure: Int,
        val beats: Int,
        val beatUnit: Int,
        val events: List<Ev>,
        val totalSamples: Long,
        val samplesPerTick: Double,
        val timbre: String,
        val loop: Boolean = false,
        val subdivision: Int = 1,
        val accentEnabled: Boolean = true,
    )

    private data class Voice(
        val type: Int, // 0 tone, 1 percussion, 2 click
        val freq: Double,
        val startSample: Long,
        val durationSamples: Long,
        val technique: String,
        val accent: Boolean = false,
        val seed: Int = 0,
        val gain: Float = 1f,
    )

    private data class Timbre(
        val weights: DoubleArray,
        val decay: Double,
        val attack: Double,
        val drive: Double,
        val gain: Double,
    )

    private val profiles = mapOf(
        "steel" to Timbre(doubleArrayOf(1.0, 0.54, 0.33, 0.2, 0.12, 0.075, 0.05), 2.8, 0.002, 0.0, 1.0),
        "nylon" to Timbre(doubleArrayOf(1.0, 0.38, 0.19, 0.09, 0.045), 3.4, 0.006, 0.0, 0.95),
        "clean" to Timbre(doubleArrayOf(1.0, 0.45, 0.25, 0.12, 0.07, 0.035), 2.5, 0.003, 0.0, 0.95),
        "warm" to Timbre(doubleArrayOf(1.0, 0.28, 0.12, 0.05), 2.0, 0.008, 0.0, 0.95),
        "overdrive" to Timbre(doubleArrayOf(1.0, 0.72, 0.48, 0.32, 0.2, 0.12), 3.0, 0.002, 2.6, 0.62),
    )

    private val lock = Any()
    private val mainHandler = Handler(Looper.getMainLooper())

    private var song: Song? = null
    private var playing = false
    private var metronomeOn = true
    private var generation = 0L
    private var currentSample = 0L
    private var eventIndex = 0
    private val voices = ArrayList<Voice>()
    private val mix = FloatArray(BLOCK)
    private val pcm = ShortArray(BLOCK)
    private var sink: EventChannel.EventSink? = null
    private var lastEmitAt = 0L
    @Volatile
    private var running = true

    private val track: AudioTrack = buildStreamingTrack()
    @Volatile
    private var previewTrack: AudioTrack? = null

    init {
        startAudioThread()
    }

    private fun attributes(): AudioAttributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_MEDIA)
        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
        .build()

    private fun buildStreamingTrack(): AudioTrack {
        val minBytes = AudioTrack.getMinBufferSize(SR, AudioFormat.CHANNEL_OUT_MONO, AudioFormat.ENCODING_PCM_16BIT)
        // Keep the streaming buffer small so the moving light and scored
        // practice results track what the listener actually hears.
        val bytes = max(minBytes, 4096)
        return AudioTrack.Builder()
            .setAudioAttributes(attributes())
            .setAudioFormat(
                AudioFormat.Builder()
                    .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                    .setSampleRate(SR)
                    .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                    .build(),
            )
            .setBufferSizeInBytes(bytes)
            .setTransferMode(AudioTrack.MODE_STREAM)
            .build()
    }

    fun setEventSink(value: EventChannel.EventSink?) {
        sink = value
    }

    private fun post(map: Map<String, Any?>) {
        mainHandler.post {
            try {
                sink?.success(map)
            } catch (_: Throwable) {
                // The Flutter engine may already be detached.
            }
        }
    }

    private fun safelyPauseAndFlush() {
        try {
            if (track.playState == AudioTrack.PLAYSTATE_PLAYING) track.pause()
            track.flush()
        } catch (_: Throwable) {
        }
    }

    private fun number(value: Any?, fallback: Double): Double = (value as? Number)?.toDouble() ?: fallback
    private fun intNumber(value: Any?, fallback: Int): Int = (value as? Number)?.toInt() ?: fallback

    fun configure(args: Map<*, *>) {
        val bpm = number(args["bpm"], 90.0).coerceIn(20.0, 320.0)
        val ticksPerMeasure = intNumber(args["ticksPerMeasure"], 3840).coerceAtLeast(240)
        val totalTicks = intNumber(args["totalTicks"], 0).coerceAtLeast(0)
        val beats = intNumber(args["beats"], 4).coerceIn(1, 16)
        val beatUnit = intNumber(args["beatUnit"], 4).coerceIn(1, 16)
        val timbre = (args["timbre"] as? String) ?: "steel"
        val rawEvents = args["events"] as? List<*> ?: emptyList<Any>()
        val events = ArrayList<Ev>(rawEvents.size)
        for (raw in rawEvents) {
            val m = raw as? Map<*, *> ?: continue
            val rawMidis = m["midis"] as? List<*> ?: emptyList<Any>()
            val midis = IntArray(rawMidis.size) { i -> intNumber(rawMidis[i], 0) }
            events.add(
                Ev(
                    tick = intNumber(m["tick"], 0),
                    duration = intNumber(m["duration"], 240),
                    kind = (m["kind"] as? String) ?: "note",
                    midis = midis,
                    direction = (m["direction"] as? String) ?: "down",
                    technique = (m["technique"] as? String) ?: "none",
                ),
            )
        }
        events.sortBy { it.tick }
        val samplesPerTick = 60.0 * SR / (bpm * TICKS_PER_QUARTER)
        val nextSong = Song(
            bpm = bpm,
            totalTicks = totalTicks,
            ticksPerMeasure = ticksPerMeasure,
            beats = beats,
            beatUnit = beatUnit,
            events = events,
            totalSamples = (totalTicks * samplesPerTick).toLong().coerceAtLeast(0),
            samplesPerTick = samplesPerTick,
            timbre = if (profiles.containsKey(timbre)) timbre else "steel",
            loop = false,
            subdivision = 1,
            accentEnabled = true,
        )
        val volume = number(args["volume"], 0.78).toFloat().coerceIn(0f, 1f)
        synchronized(lock) {
            generation++
            playing = false
            safelyPauseAndFlush()
            song = nextSong
            metronomeOn = args["metronome"] == true
            currentSample = 0
            eventIndex = 0
            voices.clear()
            try {
                track.setVolume(volume)
            } catch (_: Throwable) {
            }
        }
    }

    fun play(fromTick: Double) {
        synchronized(lock) {
            val s = song ?: return
            if (s.totalSamples <= 0) return
            generation++
            safelyPauseAndFlush()
            currentSample = (fromTick.coerceAtLeast(0.0) * s.samplesPerTick).toLong()
                .coerceIn(0L, s.totalSamples)
            eventIndex = lowerBound(s, currentSample)
            voices.clear()
            playing = true
            lastEmitAt = 0
            try {
                track.play()
            } catch (_: Throwable) {
                playing = false
            }
            val tick = currentSample / s.samplesPerTick
            post(mapOf("tick" to tick, "playing" to playing, "completed" to false))
        }
    }

    /**
     * Standalone metronome: one looping measure of clicks, with an optional
     * accent on beat one and 1–4 subdivisions per beat. It uses the same
     * sample-accurate renderer as the in-score click so an empty score is
     * never needed just to keep time.
     */
    fun startMetronome(args: Map<*, *>) {
        val bpm = number(args["bpm"], 100.0).coerceIn(30.0, 300.0)
        val beats = intNumber(args["beats"], 4).coerceIn(1, 12)
        val beatUnit = intNumber(args["beatUnit"], 4).coerceIn(2, 16)
        val subdivision = intNumber(args["subdivision"], 1).coerceIn(1, 4)
        val accent = args["accent"] != false
        val volume = number(args["volume"], 0.78).toFloat().coerceIn(0f, 1f)
        val ticksPerMeasure = (TICKS_PER_QUARTER * 4.0 * beats / beatUnit).roundToInt().coerceAtLeast(240)
        val samplesPerTick = 60.0 * SR / (bpm * TICKS_PER_QUARTER)
        val nextSong = Song(
            bpm = bpm,
            totalTicks = ticksPerMeasure,
            ticksPerMeasure = ticksPerMeasure,
            beats = beats,
            beatUnit = beatUnit,
            events = emptyList(),
            totalSamples = (ticksPerMeasure * samplesPerTick).roundToInt().toLong(),
            samplesPerTick = samplesPerTick,
            timbre = "steel",
            loop = true,
            subdivision = subdivision,
            accentEnabled = accent,
        )
        synchronized(lock) {
            generation++
            playing = false
            safelyPauseAndFlush()
            song = nextSong
            metronomeOn = true
            currentSample = 0
            eventIndex = 0
            voices.clear()
            try {
                track.setVolume(volume)
                track.play()
            } catch (_: Throwable) {
                playing = false
            }
            playing = true
            lastEmitAt = 0
            post(mapOf("tick" to 0.0, "playing" to true, "completed" to false))
        }
    }

    fun pause() {
        synchronized(lock) {
            if (!playing) return
            generation++
            playing = false
            safelyPauseAndFlush()
            val s = song ?: return
            post(mapOf("tick" to currentSample / s.samplesPerTick, "playing" to false, "completed" to false))
        }
    }

    fun stop() {
        synchronized(lock) {
            generation++
            playing = false
            safelyPauseAndFlush()
            currentSample = 0
            eventIndex = 0
            voices.clear()
            post(mapOf("tick" to 0.0, "playing" to false, "completed" to false))
        }
    }

    fun setMetronome(enabled: Boolean) {
        synchronized(lock) { metronomeOn = enabled }
    }

    fun setVolume(value: Double) {
        try {
            track.setVolume(value.toFloat().coerceIn(0f, 1f))
        } catch (_: Throwable) {
        }
    }

    private fun lowerBound(s: Song, sample: Long): Int {
        var lo = 0
        var hi = s.events.size
        while (lo < hi) {
            val mid = (lo + hi) ushr 1
            val evSample = (s.events[mid].tick * s.samplesPerTick).toLong()
            if (evSample < sample) lo = mid + 1 else hi = mid
        }
        return lo
    }

    private fun startAudioThread() {
        Thread({
            while (running) {
                var frames = 0
                var gen = 0L
                synchronized(lock) {
                    val s = song
                    if (playing && s != null) {
                        frames = renderBlock(s)
                        gen = generation
                    }
                }
                if (frames <= 0) {
                    try {
                        Thread.sleep(6)
                    } catch (_: InterruptedException) {
                    }
                    continue
                }
                val written = try {
                    track.write(pcm, 0, frames)
                } catch (_: Throwable) {
                    0
                }
                if (written <= 0) {
                    try {
                        Thread.sleep(4)
                    } catch (_: InterruptedException) {
                    }
                    continue
                }
                var completed = false
                var tick = 0.0
                synchronized(lock) {
                    val s = song
                    if (s != null && gen == generation && playing) {
                        currentSample += written
                        if (currentSample >= s.totalSamples) {
                            if (s.loop) {
                                // One measure finished: restart on the very
                                // next block without stopping the AudioTrack.
                                currentSample = 0
                                eventIndex = 0
                                voices.clear()
                                tick = 0.0
                            } else {
                                // Let the already-written tail drain instead
                                // of flushing the final fraction of a second.
                                currentSample = s.totalSamples
                                playing = false
                                completed = true
                            }
                        }
                        if (currentSample > 0) tick = currentSample / s.samplesPerTick
                    }
                }
                if (completed) {
                    post(mapOf("tick" to tick, "playing" to false, "completed" to true))
                } else {
                    val now = SystemClock.elapsedRealtime()
                    if (now - lastEmitAt >= 30) {
                        lastEmitAt = now
                        post(mapOf("tick" to tick, "playing" to true, "completed" to false))
                    }
                }
            }
        }, "tabloom-audio").apply { isDaemon = true; start() }
    }

    /** Renders one block into `pcm`; caller must hold [lock]. */
    private fun renderBlock(s: Song): Int {
        if (currentSample >= s.totalSamples) return 0
        val frames = min(BLOCK.toLong(), s.totalSamples - currentSample).toInt()
        val blockStart = currentSample
        val blockEnd = blockStart + frames

        // Start all note events whose first sample falls inside this block.
        while (eventIndex < s.events.size) {
            val ev = s.events[eventIndex]
            val at = (ev.tick * s.samplesPerTick).toLong()
            if (at >= blockEnd) break
            triggerEvent(ev, at, s)
            eventIndex++
        }

        // Schedule metronome ticks for this block. The base pulse follows the
        // denominator (6/8 gets six eighth-note beats per measure); optional
        // subdivisions fill the space between those base beats.
        val sub = s.subdivision.coerceAtLeast(1)
        val ticksPerBeat = TICKS_PER_QUARTER * 4.0 / s.beatUnit
        val samplesPerBeat = s.samplesPerTick * ticksPerBeat
        val samplesPerClick = samplesPerBeat / sub
        val clicksPerMeasure = s.beats * sub
        if (metronomeOn && samplesPerClick > 1.0) {
            val firstClick = ceil(blockStart / samplesPerClick).toLong()
            val endClick = floor((blockEnd - 1) / samplesPerClick).toLong()
            for (slot in firstClick..endClick) {
                val at = (slot * samplesPerClick).toLong()
                val inMeasure = (slot % clicksPerMeasure).toInt()
                val isMainBeat = inMeasure % sub == 0
                val accent = s.accentEnabled && inMeasure == 0
                voices.add(
                    Voice(
                        type = 2,
                        freq = if (accent) 1650.0 else if (isMainBeat) 1080.0 else 880.0,
                        startSample = at,
                        durationSamples = (SR * 0.055).toLong(),
                        technique = "none",
                        accent = accent,
                        gain = if (accent) 1.05f else if (isMainBeat) 0.72f else 0.4f,
                    ),
                )
            }
        }

        java.util.Arrays.fill(mix, 0f)
        for (v in voices) {
            val endSample = v.startSample + v.durationSamples
            if (endSample <= blockStart) continue
            val from = max(v.startSample, blockStart)
            val to = min(endSample, blockEnd)
            if (to <= from) continue
            for (absSample in from until to) {
                val local = absSample - v.startSample
                val i = (absSample - blockStart).toInt()
                mix[i] += voiceSample(s, v, local)
            }
        }
        voices.removeAll { v -> v.startSample + v.durationSamples <= blockEnd }

        for (i in 0 until frames) {
            // The gentle saturation stops huge six-string strums clipping hard.
            val sample = tanh(mix[i].toDouble() * 0.95).toFloat()
            val amp = (sample * 30000f).toInt().coerceIn(-32768, 32767)
            pcm[i] = amp.toShort()
        }
        return frames
    }

    private fun triggerEvent(ev: Ev, at: Long, s: Song) {
        when (ev.kind) {
            "rest" -> return
            "percussion", "mute" -> {
                val isMute = ev.kind == "mute"
                voices.add(
                    Voice(
                        type = 1,
                        freq = 90.0,
                        startSample = at,
                        durationSamples = (SR * (if (isMute) 0.085 else 0.22)).toLong(),
                        technique = ev.technique,
                        seed = ev.tick,
                        gain = if (isMute) 0.22f else 0.48f,
                    ),
                )
                return
            }
            "note", "strum", "pick" -> {
                if (ev.midis.isEmpty()) return
                val durTicks = max(ev.duration, 45)
                val durSec = durTicks / (s.bpm * TICKS_PER_QUARTER)
                val strum = ev.kind == "strum" || (ev.kind == "pick" && ev.midis.size > 1)
                val staggerSec = if (ev.kind == "strum") 0.016 else if (strum) 0.022 else 0.0
                for ((i, midi) in ev.midis.withIndex()) {
                    val start = at + (i * staggerSec * SR).toLong()
                    val tech = ev.technique
                    val dur = when (tech) {
                        "palmMute", "choke" -> min(durSec, 0.17)
                        "harmonic" -> max(durSec * 1.2, 0.5).coerceAtMost(2.6)
                        else -> max(durSec * 1.1, 0.15).coerceAtMost(3.2)
                    }
                    val gain = when (tech) {
                        "hammerOn", "pullOff" -> 0.78f
                        "palmMute" -> 0.62f
                        "choke" -> 0.48f
                        "harmonic" -> 0.75f
                        "tap" -> 0.8f
                        else -> 0.95f
                    }
                    voices.add(
                        Voice(
                            type = 0,
                            freq = midiToFreq(midi),
                            startSample = start,
                            durationSamples = (dur * SR).toLong(),
                            technique = tech,
                            gain = gain,
                        ),
                    )
                }
            }
        }
    }

    private fun midiToFreq(midi: Int): Double = 440.0 * 2.0.pow((midi - 69) / 12.0)

    private fun profileOf(name: String): Timbre = profiles[name] ?: profiles.getValue("steel")

    private fun noiseAt(i: Long, seed: Int): Double {
        var x = (i * 1103515245L + seed * 12345L + 12345L) and 0x7fffffffL
        x = (x xor (x shr 13)) * 1274126177L
        x = (x xor (x shr 16)) and 0x7fffffffL
        return (x.toDouble() / 0x7fffffffL) * 2.0 - 1.0
    }

    private fun voiceSample(s: Song, v: Voice, local: Long): Float {
        val t = local.toDouble() / SR
        val total = v.durationSamples.toDouble() / SR
        if (t >= total) return 0f

        if (v.type == 2) {
            // Metronome: a dry, short tick with a wooden mid-frequency body.
            val n = noiseAt(local, if (v.accent) 77 else 31)
            val env = exp(-t * 95.0)
            val body = sin(2.0 * Math.PI * v.freq * t) + 0.35 * sin(2.0 * Math.PI * v.freq * 1.48 * t)
            return ((body * 0.8 + n * 0.25) * env * 0.23 * v.gain).toFloat()
        }

        if (v.type == 1) {
            // Percussive slap / muted-string hit.
            val n = noiseAt(local, v.seed)
            val thump = sin(2.0 * Math.PI * (95.0 + 30.0 * exp(-t * 35.0)) * t) * exp(-t * 30.0)
            val crack = n * exp(-t * 62.0)
            val snap = sin(2.0 * Math.PI * 760.0 * t) * exp(-t * 75.0) * 0.25
            return ((thump * 0.7 + crack * 0.55 + snap) * 0.42 * v.gain).toFloat()
        }

        val prof = profileOf(s.timbre)
        var pitch = v.freq
        when (v.technique) {
            "bendHalf" -> pitch *= 2.0.pow((1.0 * min(1.0, t / 0.16)) / 12.0)
            "bendFull" -> pitch *= 2.0.pow((2.0 * min(1.0, t / 0.16)) / 12.0)
            "bendRelease" -> {
                val rise = if (t < 0.14) t / 0.14 else max(0.0, 1.0 - (t - 0.22) / 0.2)
                pitch *= 2.0.pow((2.0 * rise) / 12.0)
            }
            "slideUp" -> pitch *= 2.0.pow((2.0 * min(1.0, t / 0.1)) / 12.0)
            "slideDown" -> pitch *= 2.0.pow((-2.0 * min(1.0, t / 0.1)) / 12.0)
            "vibrato" -> pitch *= 1.0 + 0.012 * sin(2.0 * Math.PI * 5.4 * t) * min(1.0, t / 0.25)
            "tap" -> pitch *= 1.0 + 0.002 * sin(2.0 * Math.PI * 11.0 * t)
        }

        val attackTau = when (v.technique) {
            "hammerOn", "pullOff" -> 0.0015
            "palmMute", "choke" -> 0.001
            "harmonic" -> 0.004
            else -> prof.attack
        }
        val decayRate = when (v.technique) {
            "palmMute", "choke" -> 8.5
            "harmonic" -> 1.7
            else -> prof.decay
        }
        var env = (1.0 - exp(-t / attackTau)) * exp(-t * decayRate)
        val release = total - t
        if (release < 0.035) env *= max(0.0, release / 0.035)

        val phase = 2.0 * Math.PI * pitch * t
        var sum = 0.0
        if (v.technique == "harmonic") {
            // Touch harmonic: glassy octave with a tiny twelfth partial.
            sum = sin(phase * 2.0) + 0.18 * sin(phase * 4.0) * exp(-t * 3.5)
        } else {
            for (h in prof.weights.indices) {
                val harmonic = h + 1
                if (pitch * harmonic > SR * 0.43) break
                sum += prof.weights[h] * sin(phase * harmonic + h * 0.35)
            }
            if (prof.drive > 0.0) {
                sum = tanh(sum * prof.drive) / tanh(prof.drive)
            }
        }
        // A little body ring for the first few milliseconds helps plucked notes
        // feel less like pure sine oscillators.
        val pick = noiseAt(local, (v.freq * 13).toInt()) * exp(-t * 190.0) * 0.08
        return ((sum + pick) * env * 0.225 * prof.gain * v.gain).toFloat()
    }

    fun preview(midis: List<Int>, timbre: String) {
        if (midis.isEmpty()) return
        val safeTimbre = if (profiles.containsKey(timbre)) timbre else "steel"
        Thread {
            val secs = 1.6
            val n = (SR * secs).toInt()
            val previewSong = Song(
                bpm = 100.0,
                totalTicks = 960,
                ticksPerMeasure = 3840,
                beats = 4,
                beatUnit = 4,
                events = emptyList(),
                totalSamples = n.toLong(),
                samplesPerTick = 15.0,
                timbre = safeTimbre,
            )
            val buffer = FloatArray(n)
            val sorted = midis.distinct().sorted()
            for ((i, midi) in sorted.withIndex()) {
                val start = (i * 0.022 * SR).toLong()
                val v = Voice(
                    type = 0,
                    freq = midiToFreq(midi),
                    startSample = 0,
                    durationSamples = (1.45 * SR).toLong(),
                    technique = "none",
                    gain = 0.9f,
                )
                val count = min(v.durationSamples, (n - start)).toInt()
                for (local in 0 until count) {
                    buffer[(start + local).toInt()] += voiceSample(previewSong, v, local.toLong())
                }
            }
            val data = ShortArray(n) { i ->
                (tanh(buffer[i].toDouble()) * 28000.0).toInt().coerceIn(-32768, 32767).toShort()
            }
            playStatic(data, 0.9f)
        }.start()
    }

    fun click(accent: Boolean) {
        val n = (SR * 0.08).toInt()
        val freq = if (accent) 1650.0 else 1080.0
        val data = ShortArray(n) { i ->
            val t = i.toDouble() / SR
            val v = sin(2.0 * Math.PI * freq * t) * exp(-t * 95.0) * 0.55
            (v * 30000.0).toInt().coerceIn(-32768, 32767).toShort()
        }
        playStatic(data, 0.9f)
    }

    private fun playStatic(data: ShortArray, volume: Float) {
        try {
            val old = previewTrack
            previewTrack = null
            try {
                old?.stop()
                old?.release()
            } catch (_: Throwable) {
            }
            val bytes = data.size * 2
            val t = AudioTrack.Builder()
                .setAudioAttributes(attributes())
                .setAudioFormat(
                    AudioFormat.Builder()
                        .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                        .setSampleRate(SR)
                        .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                        .build(),
                )
                .setBufferSizeInBytes(bytes)
                .setTransferMode(AudioTrack.MODE_STATIC)
                .build()
            t.write(data, 0, data.size)
            t.setVolume(volume)
            previewTrack = t
            t.play()
            val durationMs = (data.size * 1000L / SR).toLong()
            mainHandler.postDelayed({
                if (previewTrack === t) {
                    previewTrack = null
                    try {
                        t.stop()
                        t.release()
                    } catch (_: Throwable) {
                    }
                }
            }, durationMs + 60)
        } catch (_: Throwable) {
        }
    }
}
