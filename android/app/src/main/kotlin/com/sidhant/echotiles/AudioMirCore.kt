package com.sidhant.echotiles

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.ln
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Pure-Kotlin DSP core extracted from [AudioMirEngine] so all core MIR math
 * (unique log filterbank, median HPSS helper, autocorrelation tempogram, Ellis DP
 * beat tracking, smoothing, and normalization) can be unit-tested on the JVM
 * in under 1 second via `./gradlew testDebugUnitTest` with zero emulator.
 */
object AudioMirCore {

    data class TempoResult(
        val bpm: Double,
        val periodFrames: Double,
        val confidence: Float,
    )

    data class UniqueLogBands(
        val bandLo: IntArray,
        val bandHi: IntArray,
        val bandCenterHz: FloatArray,
        val count: Int,
        val kickEndBand: Int,
        val bassEndBand: Int,
        val melodyEndBand: Int,
    )

    fun buildUniqueLogBands(
        sampleRate: Int,
        fftSize: Int,
        fMin: Double = 35.0,
        fMax: Double = 10500.0,
        targetBands: Int = 36,
    ): UniqueLogBands {
        val halfFft = fftSize / 2
        val hzPerBin = sampleRate.toDouble() / fftSize
        val logMin = ln(fMin)
        val logMax = ln(fMax)
        val loList = ArrayList<Int>(targetBands)
        val hiList = ArrayList<Int>(targetBands)
        val fcList = ArrayList<Float>(targetBands)
        var prevLo = -1
        var prevHi = -1
        var kickEnd = 2
        var bassEnd = 4
        var melodyEnd = 10

        for (b in 0 until targetBands) {
            val f0 = exp(logMin + (logMax - logMin) * b / targetBands)
            val f1 = exp(logMin + (logMax - logMin) * (b + 1) / targetBands)
            val lo = (f0 / hzPerBin).roundToInt().coerceIn(1, halfFft - 2)
            val hi = max(lo + 1, (f1 / hzPerBin).roundToInt().coerceIn(2, halfFft - 1))
            if (lo == prevLo && hi == prevHi) continue
            prevLo = lo
            prevHi = hi
            val fc = sqrt((lo * hzPerBin) * (hi * hzPerBin))
            loList.add(lo)
            hiList.add(hi)
            fcList.add(fc.toFloat())
            val idx = loList.size
            if (fc <= 145.0) kickEnd = idx
            if (fc <= 290.0) bassEnd = idx
            if (fc <= 3600.0) melodyEnd = idx
        }

        val count = loList.size
        kickEnd = kickEnd.coerceIn(2, max(2, count / 4))
        bassEnd = bassEnd.coerceIn(kickEnd + 1, max(kickEnd + 1, count / 2))
        melodyEnd = melodyEnd.coerceIn(bassEnd + 2, max(bassEnd + 2, count - 3))
        return UniqueLogBands(
            bandLo = loList.toIntArray(),
            bandHi = hiList.toIntArray(),
            bandCenterHz = fcList.toFloatArray(),
            count = count,
            kickEndBand = kickEnd,
            bassEndBand = bassEnd,
            melodyEndBand = melodyEnd,
        )
    }

    /** Fast zero-allocation insertion-sort median for small odd HPSS windows. */
    fun medianInPlace(a: FloatArray, len: Int): Float {
        for (i in 1 until len) {
            val v = a[i]
            var j = i - 1
            while (j >= 0 && a[j] > v) {
                a[j + 1] = a[j]
                j--
            }
            a[j + 1] = v
        }
        return a[len ushr 1]
    }

    fun estimateTempo(odf: FloatArray, frameMs: Double): TempoResult {
        val n = odf.size
        val minBpm = 62.0
        val maxBpm = 196.0
        val minLag = max(8, (60000.0 / (maxBpm * frameMs)).roundToInt())
        val maxLag = min(n / 3, (60000.0 / (minBpm * frameMs)).roundToInt())
        if (maxLag <= minLag + 4) {
            return TempoResult(120.0, 60000.0 / (120.0 * frameMs), 0.2f)
        }

        val segLen = min(n, (55_000.0 / frameMs).roundToInt())
        var segStart = 0
        if (n > segLen) {
            var winSum = 0.0
            for (i in 0 until segLen) winSum += odf[i]
            var bestWin = winSum
            for (i in segLen until n) {
                winSum += odf[i] - odf[i - segLen]
                if (winSum > bestWin) {
                    bestWin = winSum
                    segStart = i - segLen + 1
                }
            }
        }
        val segEnd = segStart + segLen

        var mean = 0.0
        for (i in segStart until segEnd) mean += odf[i]
        mean /= segLen
        val z = FloatArray(segLen) { (odf[segStart + it] - mean).toFloat() }

        val acLimit = min(segLen / 2, maxLag * 2 + 2)
        val ac = DoubleArray(acLimit + 1)
        for (lag in minLag..acLimit) {
            var sum = 0.0
            val count = segLen - lag
            if (count <= 0) continue
            var i = 0
            var samples = 0
            while (i < count) {
                sum += z[i] * z[i + lag]
                samples++
                i += 2
            }
            ac[lag] = sum / max(1, samples)
        }

        val scores = DoubleArray(maxLag + 1)
        var bestLag = minLag
        var bestScore = -1e9
        var secondScore = -1e9
        val priorCenter = 120.0
        val priorSigmaOct = 0.85

        for (lag in minLag..maxLag) {
            val candBpm = 60000.0 / (lag * frameMs)
            val logDist = ln(candBpm / priorCenter) / ln(2.0)
            val prior = exp(-0.5 * (logDist / priorSigmaOct) * (logDist / priorSigmaOct))

            val s1 = ac[lag]
            val l2 = lag * 2
            val s2 = if (l2 <= acLimit) ac[l2] else 0.0
            val lh = lag / 2
            val sh = if (lh >= minLag && lh <= acLimit) ac[lh] else 0.0
            val comb = (s1 + 0.45 * s2 + 0.22 * sh) * prior
            scores[lag] = comb

            if (comb > bestScore) {
                secondScore = bestScore
                bestScore = comb
                bestLag = lag
            } else if (comb > secondScore && abs(lag - bestLag) > 6) {
                secondScore = comb
            }
        }

        var refinedLag = bestLag.toDouble()
        if (bestLag > minLag && bestLag < maxLag) {
            val y0 = scores[bestLag - 1]
            val y1 = scores[bestLag]
            val y2 = scores[bestLag + 1]
            val denom = y0 - 2.0 * y1 + y2
            if (abs(denom) > 1e-9) {
                refinedLag += (0.5 * (y0 - y2) / denom).coerceIn(-0.5, 0.5)
            }
        }

        val bpm = (60000.0 / (refinedLag * frameMs)).coerceIn(minBpm, maxBpm)
        val conf = if (bestScore > 1e-6) {
            ((bestScore - max(0.0, secondScore * 0.5)) / bestScore).coerceIn(0.1, 1.0).toFloat()
        } else {
            0.25f
        }
        return TempoResult(bpm, refinedLag, conf)
    }

    fun trackBeatsEllisDP(odf: FloatArray, periodFrames: Double, lambda: Double): List<Int> {
        val n = odf.size
        val tau = max(8.0, periodFrames)
        val minStep = max(4, (tau * 0.65).roundToInt())
        val maxStep = min(n - 1, (tau * 1.48).roundToInt())
        if (n <= maxStep + 4) return emptyList()

        val penalty = DoubleArray(maxStep + 1)
        for (d in minStep..maxStep) {
            val lr = ln(d / tau) / ln(2.0)
            penalty[d] = lambda * lr * lr
        }

        val dp = DoubleArray(n)
        val back = IntArray(n) { -1 }

        for (t in 0 until n) {
            var bestPrevScore = 0.0
            var bestPrev = -1
            val endD = min(maxStep, t)
            for (d in minStep..endD) {
                val cand = dp[t - d] - penalty[d]
                if (bestPrev == -1 || cand > bestPrevScore) {
                    bestPrevScore = cand
                    bestPrev = t - d
                }
            }
            dp[t] = odf[t] + (if (bestPrev >= 0 && bestPrevScore > 0.0) bestPrevScore else 0.0)
            back[t] = if (bestPrev >= 0 && bestPrevScore > 0.0) bestPrev else -1
        }

        val tailStart = max(0, n - (tau * 2.5).roundToInt())
        var cur = tailStart
        var bestTail = dp[tailStart]
        for (t in tailStart + 1 until n) {
            if (dp[t] > bestTail) {
                bestTail = dp[t]
                cur = t
            }
        }

        val reversed = ArrayList<Int>((n / tau).toInt() + 16)
        while (cur >= 0) {
            reversed.add(cur)
            cur = back[cur]
        }
        reversed.reverse()
        return reversed
    }

    fun gaussianSmooth(input: FloatArray, sigma: Double): FloatArray {
        val radius = max(1, (sigma * 2.5).roundToInt())
        val kernel = FloatArray(radius * 2 + 1)
        var kSum = 0.0
        for (i in -radius..radius) {
            val w = exp(-0.5 * (i / sigma) * (i / sigma))
            kernel[i + radius] = w.toFloat()
            kSum += w
        }
        val norm = kSum.toFloat()
        for (i in kernel.indices) kernel[i] /= norm

        val out = FloatArray(input.size)
        for (i in input.indices) {
            var acc = 0f
            for (k in -radius..radius) {
                acc += input[(i + k).coerceIn(0, input.size - 1)] * kernel[k + radius]
            }
            out[i] = acc
        }
        return out
    }

    fun robustNormalize(arr: FloatArray): FloatArray {
        if (arr.isEmpty()) return arr
        val p98 = percentile(arr, 0.985f)
        val scale = if (p98 > 1e-6f) p98 else 1f
        return FloatArray(arr.size) { (arr[it] / scale).coerceIn(0f, 1.5f) }
    }

    fun normalizePeak(arr: FloatArray): FloatArray {
        var mx = 1e-6f
        for (v in arr) if (v > mx) mx = v
        return FloatArray(arr.size) { (arr[it] / mx).coerceIn(0f, 1f) }
    }

    fun percentile(arr: FloatArray, p: Float): Float {
        if (arr.isEmpty()) return 0f
        val step = max(1, arr.size / 1024)
        val sample = FloatArray((arr.size + step - 1) / step)
        var idx = 0
        var i = 0
        while (i < arr.size && idx < sample.size) {
            sample[idx++] = arr[i]
            i += step
        }
        val trimmed = if (idx == sample.size) sample else sample.copyOf(idx)
        trimmed.sort()
        return trimmed[((trimmed.size - 1) * p).roundToInt().coerceIn(0, trimmed.size - 1)]
    }

    /** Generates a clean Hann window (exposed for JVM tests). */
    fun hannWindow(size: Int): FloatArray = FloatArray(size) { i ->
        (0.5 * (1.0 - cos(2.0 * PI * i / (size - 1)))).toFloat()
    }
}
