package com.sidhant.echotiles

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.abs
import kotlin.math.roundToInt

class AudioMirCoreTest {

    @Test
    fun `unique log bands deduplicate low-frequency bins and double kick bands at FFT 1024`() {
        val b512 = AudioMirCore.buildUniqueLogBands(sampleRate = 22050, fftSize = 512)
        val b1024 = AudioMirCore.buildUniqueLogBands(sampleRate = 22050, fftSize = 1024)

        // Verify zero duplicate (lo, hi) pairs exist.
        val pairs1024 = (0 until b1024.count).map { b1024.bandLo[it] to b1024.bandHi[it] }
        assertEquals(pairs1024.size, pairs1024.toSet().size)

        // FFT 1024 (21.53 Hz bins) yields richer kick resolution than FFT 512 (43.07 Hz bins).
        assertTrue(
            "Expected more kick bands at FFT 1024 (${b1024.kickEndBand}) than 512 (${b512.kickEndBand})",
            b1024.kickEndBand > b512.kickEndBand,
        )
    }

    @Test
    fun `medianInPlace returns exact median for odd window lengths`() {
        val a = floatArrayOf(9f, 1f, 7f, 3f, 5f, 2f, 8f)
        assertEquals(5f, AudioMirCore.medianInPlace(a, a.size), 1e-6f)

        val b = floatArrayOf(100f, 1f, 2f, 3f, 4f, 5f, 6f, 7f, 8f, 9f, 10f)
        assertEquals(6f, AudioMirCore.medianInPlace(b, b.size), 1e-6f)
    }

    @Test
    fun `estimateTempo and Ellis DP track synthetic 120 BPM and 140 BPM pulse trains`() {
        val frameMs = (256 * 1000.0) / 22050.0 // ~11.61 ms

        for (targetBpm in listOf(120.0, 140.0)) {
            val periodMs = 60000.0 / targetBpm
            val totalFrames = (30_000.0 / frameMs).roundToInt()
            val odf = FloatArray(totalFrames)
            var tMs = 200.0
            while (tMs < 29_500.0) {
                val f = (tMs / frameMs).roundToInt().coerceIn(0, totalFrames - 1)
                odf[f] = 1.0f
                if (f + 1 < totalFrames) odf[f + 1] = 0.5f
                tMs += periodMs
            }

            val smooth = AudioMirCore.gaussianSmooth(odf, 0.85)
            val result = AudioMirCore.estimateTempo(smooth, frameMs)
            assertTrue(
                "Expected ~$targetBpm BPM, got ${result.bpm}",
                abs(result.bpm - targetBpm) <= 1.8,
            )

            val beats = AudioMirCore.trackBeatsEllisDP(smooth, result.periodFrames, 7.5)
            assertTrue("Expected > 40 beats for 30s track, got ${beats.size}", beats.size > 40)
        }
    }

    @Test
    fun `robustNormalize handles spikes and empty arrays safely`() {
        assertEquals(0, AudioMirCore.robustNormalize(FloatArray(0)).size)
        val arr = FloatArray(100) { if (it == 50) 100f else 1f }
        val norm = AudioMirCore.robustNormalize(arr)
        assertEquals(1.0f, norm[0], 0.05f)
        assertTrue("Spike should clamp at 1.5", norm[50] <= 1.5f)
    }
}
