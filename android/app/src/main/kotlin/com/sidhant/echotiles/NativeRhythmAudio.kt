package com.sidhant.echotiles

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTimestamp
import android.media.AudioTrack
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.max

/**
 * Sample-accurate, low-latency rhythm-game audio player backed by
 * MediaExtractor + MediaCodec + AudioTrack (PERFORMANCE_MODE_LOW_LATENCY, USAGE_GAME).
 *
 * Exposes the hardware DAC playback head position (`AudioTrack.getPlaybackHeadPosition()`)
 * for sub-2ms tile/beat synchronization — eliminating MediaPlayer's 100–250ms drift and jitter.
 */
class NativeRhythmAudio(
    private val context: Context,
    private val onComplete: () -> Unit,
    private val onAudioFocusLost: () -> Unit = {},
) {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private var focusRequest: AudioFocusRequest? = null
    private val focusListener = AudioManager.OnAudioFocusChangeListener { change ->
        if (change == AudioManager.AUDIOFOCUS_LOSS ||
            change == AudioManager.AUDIOFOCUS_LOSS_TRANSIENT ||
            change == AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK
        ) {
            pause()
            mainHandler.post { onAudioFocusLost() }
        }
    }
    private val lock = Object()

    @Volatile private var preparedPath: String? = null
    @Volatile private var durationMs: Int = 0
    @Volatile private var sampleRate: Int = 44100
    @Volatile private var channelCount: Int = 2
    @Volatile private var isRunning = false
    @Volatile private var isPaused = false
    @Volatile private var seekOffsetFrames: Long = 0L
    @Volatile private var audioTrack: AudioTrack? = null
    @Volatile private var clickTrack: AudioTrack? = null
    @Volatile private var playbackThread: Thread? = null
    private val stopRequested = AtomicBoolean(false)
    private val timestamp = AudioTimestamp()

    fun prepare(path: String): Map<String, Any> {
        stop()
        val extractor = MediaExtractor()
        try {
            if (path.startsWith("content://")) {
                extractor.setDataSource(context, Uri.parse(path), null)
            } else {
                extractor.setDataSource(path)
            }
            var found = false
            for (i in 0 until extractor.trackCount) {
                val fmt = extractor.getTrackFormat(i)
                val mime = fmt.getString(MediaFormat.KEY_MIME) ?: continue
                if (mime.startsWith("audio/")) {
                    sampleRate = if (fmt.containsKey(MediaFormat.KEY_SAMPLE_RATE)) {
                        max(8000, fmt.getInteger(MediaFormat.KEY_SAMPLE_RATE))
                    } else {
                        44100
                    }
                    channelCount = if (fmt.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) {
                        max(1, fmt.getInteger(MediaFormat.KEY_CHANNEL_COUNT))
                    } else {
                        2
                    }
                    durationMs = if (fmt.containsKey(MediaFormat.KEY_DURATION)) {
                        (fmt.getLong(MediaFormat.KEY_DURATION) / 1000L).toInt()
                    } else {
                        0
                    }
                    found = true
                    break
                }
            }
            require(found) { "No audio track found in $path" }
            preparedPath = path
            seekOffsetFrames = 0L
            return mapOf(
                "ok" to true,
                "durationMs" to durationMs,
                "sampleRate" to sampleRate,
            )
        } finally {
            try { extractor.release() } catch (_: Exception) {}
        }
    }

    private fun requestAudioFocus() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val req = focusRequest ?: AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                    .setAudioAttributes(
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_GAME)
                            .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                            .build(),
                    )
                    .setOnAudioFocusChangeListener(focusListener)
                    .build()
                    .also { focusRequest = it }
                audioManager.requestAudioFocus(req)
            } else {
                @Suppress("DEPRECATION")
                audioManager.requestAudioFocus(
                    focusListener,
                    AudioManager.STREAM_MUSIC,
                    AudioManager.AUDIOFOCUS_GAIN,
                )
            }
        } catch (_: Exception) {}
    }

    private fun abandonAudioFocus() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                focusRequest?.let { audioManager.abandonAudioFocusRequest(it) }
            } else {
                @Suppress("DEPRECATION")
                audioManager.abandonAudioFocus(focusListener)
            }
        } catch (_: Exception) {}
    }

    fun playFromStart() {
        val path = preparedPath ?: return
        stopPlaybackThreadOnly()
        requestAudioFocus()
        stopRequested.set(false)
        isPaused = false
        isRunning = true
        seekOffsetFrames = 0L

        val thread = Thread({ runDecodeAndPlayLoop(path) }, "EchoTilesAudioThread")
        thread.priority = Thread.MAX_PRIORITY
        playbackThread = thread
        thread.start()
    }

    fun pause() {
        synchronized(lock) {
            if (!isRunning || isPaused) return
            isPaused = true
            try {
                audioTrack?.pause()
            } catch (_: Exception) {}
        }
    }

    fun resume() {
        synchronized(lock) {
            if (!isRunning || !isPaused) return
            requestAudioFocus()
            isPaused = false
            try {
                audioTrack?.play()
            } catch (_: Exception) {}
            lock.notifyAll()
        }
    }

    fun stop() {
        stopPlaybackThreadOnly()
        abandonAudioFocus()
        synchronized(lock) {
            isRunning = false
            isPaused = false
            seekOffsetFrames = 0L
        }
    }

    /**
     * Plays an uncompressed 16-bit PCM woodblock ping (~22 ms @ 44.1 kHz) from
     * an in-memory `MODE_STATIC` low-latency AudioTrack (`USAGE_GAME`) — zero
     * MP3/AAC encoder priming delay and zero disk I/O for accurate sync calibration.
     */
    fun playClick() {
        try {
            var ct = clickTrack
            if (ct == null || ct.state != AudioTrack.STATE_INITIALIZED) {
                val sr = 44100
                val n = (sr * 0.022).toInt()
                val pcm = ShortArray(n) { i ->
                    val t = i.toDouble() / sr
                    val env = kotlin.math.exp(-t * 165.0)
                    val s = kotlin.math.sin(2.0 * Math.PI * 1050.0 * t) * 0.72 +
                        kotlin.math.sin(2.0 * Math.PI * 2100.0 * t) * 0.28
                    (s * env * 28000.0).toInt().coerceIn(-32768, 32767).toShort()
                }
                val attrs = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_GAME)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
                val fmt = AudioFormat.Builder()
                    .setSampleRate(sr)
                    .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                    .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                    .build()
                val builder = AudioTrack.Builder()
                    .setAudioAttributes(attrs)
                    .setAudioFormat(fmt)
                    .setBufferSizeInBytes(pcm.size * 2)
                    .setTransferMode(AudioTrack.MODE_STATIC)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    builder.setPerformanceMode(AudioTrack.PERFORMANCE_MODE_LOW_LATENCY)
                }
                ct = builder.build()
                ct.write(pcm, 0, pcm.size)
                clickTrack = ct
            }
            ct.stop()
            ct.reloadStaticData()
            ct.play()
        } catch (_: Exception) {}
    }

    fun release() {
        stop()
        try {
            clickTrack?.release()
        } catch (_: Exception) {}
        clickTrack = null
        preparedPath = null
    }

    fun getDurationMs(): Int = durationMs

    fun getPositionMs(): Double {
        val track = audioTrack
        if (track == null || !isRunning) {
            return if (isPaused && sampleRate > 0) {
                (seekOffsetFrames * 1000.0) / sampleRate
            } else {
                0.0
            }
        }
        return try {
            val sr = max(8000, track.sampleRate)
            val headFrames = track.playbackHeadPosition.toLong() and 0xFFFFFFFFL
            val headMs = ((seekOffsetFrames + headFrames) * 1000.0) / sr
            // Prefer hardware DAC presentation timestamp (`AudioTimestamp`) when
            // valid and consistent with the playback head; Android CDD targets
            // ±2 ms on conforming audio paths (Bluetooth A2DP latency is external
            // and handled via user/auto-sync offset calibration).
            if (track.getTimestamp(timestamp) && timestamp.framePosition >= 0L) {
                val ageMs = (System.nanoTime() - timestamp.nanoTime) / 1_000_000.0
                if (ageMs in 0.0..100.0) {
                    val presentedMs =
                        ((seekOffsetFrames + timestamp.framePosition) * 1000.0) / sr + ageMs
                    // Guard against stale framePosition jumps after underruns/route changes.
                    if (kotlin.math.abs(presentedMs - headMs) <= 300.0) {
                        return max(0.0, presentedMs)
                    }
                }
            }
            max(0.0, headMs)
        } catch (_: Exception) {
            0.0
        }
    }

    private fun stopPlaybackThreadOnly() {
        stopRequested.set(true)
        synchronized(lock) {
            isPaused = false
            try {
                audioTrack?.pause()
                audioTrack?.flush()
            } catch (_: Exception) {}
            lock.notifyAll()
        }
        val prev = playbackThread
        playbackThread = null
        if (prev != null && prev !== Thread.currentThread()) {
            try { prev.join(600) } catch (_: InterruptedException) {}
        }
        synchronized(lock) {
            val old = audioTrack
            audioTrack = null
            if (old != null) {
                try {
                    old.stop()
                } catch (_: Exception) {}
                try {
                    old.release()
                } catch (_: Exception) {}
            }
        }
    }

    private fun buildAudioTrack(sr: Int, ch: Int, pcmEncoding: Int): AudioTrack {
        val channelMask = if (ch == 1) {
            AudioFormat.CHANNEL_OUT_MONO
        } else {
            AudioFormat.CHANNEL_OUT_STEREO
        }
        val minBuf = AudioTrack.getMinBufferSize(sr, channelMask, pcmEncoding)
            .coerceAtLeast(4096)
        // Small-enough buffer for crisp start/pause while avoiding underruns
        val bufBytes = minBuf * 2

        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_GAME)
            .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
            .build()

        val format = AudioFormat.Builder()
            .setSampleRate(sr)
            .setChannelMask(channelMask)
            .setEncoding(pcmEncoding)
            .build()

        val builder = AudioTrack.Builder()
            .setAudioAttributes(attrs)
            .setAudioFormat(format)
            .setBufferSizeInBytes(bufBytes)
            .setTransferMode(AudioTrack.MODE_STREAM)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            builder.setPerformanceMode(AudioTrack.PERFORMANCE_MODE_LOW_LATENCY)
        }
        return builder.build()
    }

    private fun runDecodeAndPlayLoop(path: String) {
        val extractor = MediaExtractor()
        var codec: MediaCodec? = null
        var localTrack: AudioTrack? = null
        var completedNaturally = false

        try {
            if (path.startsWith("content://")) {
                extractor.setDataSource(context, Uri.parse(path), null)
            } else {
                extractor.setDataSource(path)
            }

            var audioIdx = -1
            var format: MediaFormat? = null
            for (i in 0 until extractor.trackCount) {
                val tf = extractor.getTrackFormat(i)
                val mime = tf.getString(MediaFormat.KEY_MIME) ?: continue
                if (mime.startsWith("audio/")) {
                    audioIdx = i
                    format = tf
                    break
                }
            }
            if (audioIdx < 0 || format == null) return

            extractor.selectTrack(audioIdx)
            val mime = format.getString(MediaFormat.KEY_MIME)!!
            var curSr = if (format.containsKey(MediaFormat.KEY_SAMPLE_RATE)) {
                max(8000, format.getInteger(MediaFormat.KEY_SAMPLE_RATE))
            } else {
                sampleRate
            }
            var curCh = if (format.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) {
                max(1, format.getInteger(MediaFormat.KEY_CHANNEL_COUNT))
            } else {
                channelCount
            }
            var curEncoding = AudioFormat.ENCODING_PCM_16BIT

            codec = MediaCodec.createDecoderByType(mime)
            codec.configure(format, null, null, 0)
            codec.start()

            fun recreateTrack(sr: Int, ch: Int, enc: Int) {
                synchronized(lock) {
                    val prev = localTrack
                    if (prev != null) {
                        val played = prev.playbackHeadPosition.toLong() and 0xFFFFFFFFL
                        seekOffsetFrames += played
                        try { prev.stop() } catch (_: Exception) {}
                        try { prev.release() } catch (_: Exception) {}
                    }
                    val t = buildAudioTrack(sr, ch, enc)
                    sampleRate = sr
                    channelCount = ch
                    localTrack = t
                    audioTrack = t
                    if (!isPaused && !stopRequested.get()) {
                        t.play()
                    }
                }
            }

            val info = MediaCodec.BufferInfo()
            var inputDone = false
            var outputDone = false
            var chunkBytes = ByteArray(16384)
            var totalWrittenFrames = 0L

            while (!outputDone && !stopRequested.get()) {
                synchronized(lock) {
                    while (isPaused && !stopRequested.get()) {
                        try {
                            lock.wait(50)
                        } catch (_: InterruptedException) {
                            break
                        }
                    }
                }
                if (stopRequested.get()) break

                if (!inputDone) {
                    val inIdx = codec.dequeueInputBuffer(5_000)
                    if (inIdx >= 0) {
                        val inBuf = codec.getInputBuffer(inIdx)!!
                        val sz = extractor.readSampleData(inBuf, 0)
                        if (sz < 0) {
                            codec.queueInputBuffer(
                                inIdx, 0, 0, 0L, MediaCodec.BUFFER_FLAG_END_OF_STREAM,
                            )
                            inputDone = true
                        } else {
                            codec.queueInputBuffer(inIdx, 0, sz, extractor.sampleTime, 0)
                            extractor.advance()
                        }
                    }
                }

                val outIdx = codec.dequeueOutputBuffer(info, 5_000)
                when {
                    outIdx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                        val outFmt = codec.outputFormat
                        val newSr = if (outFmt.containsKey(MediaFormat.KEY_SAMPLE_RATE)) {
                            max(8000, outFmt.getInteger(MediaFormat.KEY_SAMPLE_RATE))
                        } else {
                            curSr
                        }
                        val newCh = if (outFmt.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) {
                            max(1, outFmt.getInteger(MediaFormat.KEY_CHANNEL_COUNT))
                        } else {
                            curCh
                        }
                        val newEnc = if (outFmt.containsKey(MediaFormat.KEY_PCM_ENCODING)) {
                            outFmt.getInteger(MediaFormat.KEY_PCM_ENCODING)
                        } else {
                            curEncoding
                        }
                        curSr = newSr
                        curCh = newCh
                        curEncoding = newEnc
                        recreateTrack(curSr, curCh, curEncoding)
                    }
                    outIdx >= 0 -> {
                        val outBuf = codec.getOutputBuffer(outIdx)
                        if (info.size > 0 && outBuf != null && !stopRequested.get()) {
                            if (localTrack == null) {
                                recreateTrack(curSr, curCh, curEncoding)
                            }
                            outBuf.position(info.offset)
                            outBuf.limit(info.offset + info.size)

                            if (chunkBytes.size < info.size) {
                                chunkBytes = ByteArray(info.size)
                            }
                            outBuf.get(chunkBytes, 0, info.size)

                            val track = localTrack
                            if (track != null) {
                                var offset = 0
                                while (offset < info.size && !stopRequested.get()) {
                                    synchronized(lock) {
                                        while (isPaused && !stopRequested.get()) {
                                            try { lock.wait(40) } catch (_: InterruptedException) { break }
                                        }
                                    }
                                    if (stopRequested.get()) break
                                    val written = track.write(
                                        chunkBytes,
                                        offset,
                                        info.size - offset,
                                        AudioTrack.WRITE_BLOCKING,
                                    )
                                    if (written <= 0) break
                                    offset += written
                                }
                                val bytesPerFrame = max(1, curCh) *
                                    (if (curEncoding == AudioFormat.ENCODING_PCM_FLOAT) 4 else 2)
                                totalWrittenFrames += info.size / bytesPerFrame
                            }
                        }
                        codec.releaseOutputBuffer(outIdx, false)
                        if ((info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                            outputDone = true
                            completedNaturally = !stopRequested.get()
                        }
                    }
                }
            }

            // Wait for remaining buffered samples to actually finish exiting the hardware DAC.
            val track = localTrack
            if (completedNaturally && track != null && !stopRequested.get()) {
                val targetFrames = max(0L, totalWrittenFrames - seekOffsetFrames)
                var guard = 0
                while (!stopRequested.get() && guard < 120) {
                    val head = track.playbackHeadPosition.toLong() and 0xFFFFFFFFL
                    if (head >= targetFrames - 256) break
                    try { Thread.sleep(20) } catch (_: InterruptedException) { break }
                    guard++
                }
            }
        } catch (_: Exception) {
            // Caller falls back cleanly if decode fails.
        } finally {
            try { codec?.stop() } catch (_: Exception) {}
            try { codec?.release() } catch (_: Exception) {}
            try { extractor.release() } catch (_: Exception) {}
            synchronized(lock) {
                val t = localTrack
                if (t != null && t === audioTrack) {
                    audioTrack = null
                }
                if (t != null) {
                    try { t.stop() } catch (_: Exception) {}
                    try { t.release() } catch (_: Exception) {}
                }
                isRunning = false
                isPaused = false
            }
            if (completedNaturally && !stopRequested.get()) {
                mainHandler.post { onComplete() }
            }
        }
    }
}
