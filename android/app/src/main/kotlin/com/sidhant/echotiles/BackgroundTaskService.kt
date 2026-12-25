package com.sidhant.echotiles

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.PowerManager

/**
 * Lightweight Android Foreground Service (`dataSync`) that displays a silent
 * progress notification and holds a timed partial CPU WakeLock while the user
 * switches apps during short download/analysis bursts.
 *
 * Important Android 14+ (API 34–36) caveats:
 * - `WIFI_MODE_FULL_HIGH_PERF` was deprecated in API 34 and
 *   `WIFI_MODE_FULL_LOW_LATENCY` only activates while in the foreground with
 *   the screen on, so no `WifiLock` is held here.
 * - `dataSync` shares a 6-hour-per-24h quota and throws
 *   `ForegroundServiceStartNotAllowedException` if started from the background;
 *   `onTimeout()` stops cleanly to avoid `RemoteServiceException`.
 * - For guaranteed multi-minute background transfers after process death,
 *   migrating download scheduling to `WorkManager` is the recommended follow-up.
 */
class BackgroundTaskService : Service() {

    private var wakeLock: PowerManager.WakeLock? = null
    private var notificationManager: NotificationManager? = null

    override fun onCreate() {
        super.onCreate()
        notificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        ensureChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent == null || intent.action == ACTION_STOP) {
            releaseWakeLock()
            stopForegroundCompat()
            stopSelf()
            return START_NOT_STICKY
        }

        val title = intent.getStringExtra(EXTRA_TITLE) ?: "Echo Tiles"
        val text = intent.getStringExtra(EXTRA_TEXT) ?: "Preparing song in background..."
        val progress = intent.getIntExtra(EXTRA_PROGRESS, 0).coerceIn(0, 100)
        val indeterminate = intent.getBooleanExtra(EXTRA_INDETERMINATE, false)

        acquireWakeLock()
        val notification = buildNotification(title, text, progress, indeterminate)

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC,
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        } catch (_: Exception) {
            // Gracefully ignore OS foreground-start restrictions so in-flight work continues.
            try {
                notificationManager?.notify(NOTIFICATION_ID, notification)
            } catch (_: Exception) {}
        }

        return START_NOT_STICKY
    }

    // Required on Android 15/16 (targetSdk 35+) so dataSync timeout stops promptly
    // instead of crashing the app with RemoteServiceException.
    override fun onTimeout(startId: Int, fgsType: Int) {
        releaseWakeLock()
        stopForegroundCompat()
        stopSelf(startId)
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        releaseWakeLock()
        stopForegroundCompat()
        super.onDestroy()
    }

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Background Song Processing",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = "Shows progress while songs download and analyze beats in the background."
                setShowBadge(false)
                enableVibration(false)
                setSound(null, null)
            }
            notificationManager?.createNotificationChannel(channel)
        }
    }

    private fun buildNotification(
        title: String,
        text: String,
        progress: Int,
        indeterminate: Boolean,
    ): Notification {
        val launchIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val piFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        val contentIntent = PendingIntent.getActivity(this, 0, launchIntent, piFlags)

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }

        builder
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(text)
            .setContentIntent(contentIntent)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setProgress(100, progress, indeterminate)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        }
        return builder.build()
    }

    private fun acquireWakeLock() {
        try {
            if (wakeLock == null) {
                val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                wakeLock = pm.newWakeLock(
                    PowerManager.PARTIAL_WAKE_LOCK,
                    "EchoTiles::BackgroundSongWakeLock",
                ).apply {
                    setReferenceCounted(false)
                }
            }
            wakeLock?.let { wl ->
                if (!wl.isHeld) {
                    // Auto-release safety cap (10 minutes max per active queue burst).
                    wl.acquire(10 * 60 * 1000L)
                }
            }
        } catch (_: Exception) {}
    }

    private fun releaseWakeLock() {
        try {
            wakeLock?.let { wl ->
                if (wl.isHeld) wl.release()
            }
        } catch (_: Exception) {}
    }

    private fun stopForegroundCompat() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
        } catch (_: Exception) {}
    }

    companion object {
        const val CHANNEL_ID = "echotiles_bg_jobs"
        const val NOTIFICATION_ID = 4201
        const val ACTION_START_OR_UPDATE = "com.sidhant.echotiles.BG_UPDATE"
        const val ACTION_STOP = "com.sidhant.echotiles.BG_STOP"
        const val EXTRA_TITLE = "title"
        const val EXTRA_TEXT = "text"
        const val EXTRA_PROGRESS = "progress"
        const val EXTRA_INDETERMINATE = "indeterminate"

        fun startOrUpdate(
            context: Context,
            title: String,
            text: String,
            progress: Int,
            indeterminate: Boolean,
        ) {
            val intent = Intent(context, BackgroundTaskService::class.java).apply {
                action = ACTION_START_OR_UPDATE
                putExtra(EXTRA_TITLE, title)
                putExtra(EXTRA_TEXT, text)
                putExtra(EXTRA_PROGRESS, progress)
                putExtra(EXTRA_INDETERMINATE, indeterminate)
            }
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (_: Exception) {
                try {
                    context.startService(intent)
                } catch (_: Exception) {}
            }
        }

        fun stop(context: Context) {
            try {
                val intent = Intent(context, BackgroundTaskService::class.java).apply {
                    action = ACTION_STOP
                }
                context.startService(intent)
            } catch (_: Exception) {}
        }
    }
}
