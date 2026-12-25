package com.sidhant.echotiles

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val analyzerChannelName = "com.sidhant.echotiles/audio_analyzer"
    private val audioChannelName = "com.sidhant.echotiles/rhythm_audio"
    private val bgChannelName = "com.sidhant.echotiles/background_service"
    private val analyzerExecutor = Executors.newSingleThreadExecutor { r ->
        Thread(r, "EchoTilesMirAnalyzer").apply { priority = Thread.NORM_PRIORITY }
    }
    private val audioExecutor = Executors.newSingleThreadExecutor { r ->
        Thread(r, "EchoTilesAudioPrep").apply { priority = Thread.NORM_PRIORITY + 1 }
    }
    private val mainHandler = Handler(Looper.getMainLooper())
    private var rhythmAudio: NativeRhythmAudio? = null
    private var audioChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, analyzerChannelName)
            .setMethodCallHandler { call, result ->
                if (call.method == "analyzeAudio") {
                    val path = call.argument<String>("path")
                    if (path.isNullOrBlank()) {
                        result.error("INVALID_PATH", "Audio path is empty", null)
                        return@setMethodCallHandler
                    }
                    analyzerExecutor.execute {
                        try {
                            val data = AudioMirEngine.analyzeAudioFile(this@MainActivity, path)
                            mainHandler.post { result.success(data) }
                        } catch (e: Exception) {
                            android.util.Log.e("EchoTilesMIR", "analyzeAudio failed for $path", e)
                            mainHandler.post {
                                result.error(
                                    "ANALYZE_FAILED",
                                    e.message ?: "Failed to analyze audio",
                                    null,
                                )
                            }
                        }
                    }
                } else {
                    result.notImplemented()
                }
            }

        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, audioChannelName)
        audioChannel = ch
        rhythmAudio = NativeRhythmAudio(
            context = this,
            onComplete = {
                ch.invokeMethod("onComplete", null)
            },
            onAudioFocusLost = {
                ch.invokeMethod("onAudioFocusLost", null)
            },
        )

        ch.setMethodCallHandler { call, result ->
            val player = rhythmAudio
            if (player == null) {
                result.error("NO_PLAYER", "Audio engine unavailable", null)
                return@setMethodCallHandler
            }
            when (call.method) {
                "prepare" -> {
                    val path = call.argument<String>("path")
                    if (path.isNullOrBlank()) {
                        result.error("INVALID_PATH", "Audio path is empty", null)
                        return@setMethodCallHandler
                    }
                    audioExecutor.execute {
                        try {
                            val info = player.prepare(path)
                            mainHandler.post { result.success(info) }
                        } catch (e: Exception) {
                            mainHandler.post {
                                result.error("PREPARE_FAILED", e.message ?: "Prepare failed", null)
                            }
                        }
                    }
                }
                "play" -> {
                    player.playFromStart()
                    result.success(true)
                }
                "pause" -> {
                    player.pause()
                    result.success(true)
                }
                "resume" -> {
                    player.resume()
                    result.success(true)
                }
                "stop" -> {
                    player.stop()
                    result.success(true)
                }
                "getPositionMs" -> {
                    result.success(player.getPositionMs())
                }
                "getDurationMs" -> {
                    result.success(player.getDurationMs())
                }
                "playCalibrationClick" -> {
                    player.playClick()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, bgChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "update" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
                            PackageManager.PERMISSION_GRANTED
                        ) {
                            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1002)
                        }
                        val title = call.argument<String>("title") ?: "Echo Tiles"
                        val text = call.argument<String>("text") ?: "Preparing songs..."
                        val progress = (call.argument<Int>("progress") ?: 0).coerceIn(0, 100)
                        val indeterminate = call.argument<Boolean>("indeterminate") ?: false
                        BackgroundTaskService.startOrUpdate(
                            this@MainActivity,
                            title,
                            text,
                            progress,
                            indeterminate,
                        )
                        result.success(true)
                    }
                    "stop" -> {
                        BackgroundTaskService.stop(this@MainActivity)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        rhythmAudio?.release()
        rhythmAudio = null
        analyzerExecutor.shutdownNow()
        audioExecutor.shutdownNow()
        super.onDestroy()
    }
}
