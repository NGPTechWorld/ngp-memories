package com.ngptechworld.memories

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

/**
 * Keeps an in-app backup or restore alive as a dataSync foreground service, and shows its
 * progress with a «إيقاف» action. The action never stops the run by itself: it opens the app,
 * which asks the user to confirm.
 *
 * Android 15+ gives dataSync services a time budget and calls [onTimeout] when it runs out; the
 * service must stop within seconds or the app crashes. It stops at once and tells Dart, which
 * cancels the run and records it as interrupted, so the next run resumes from the laptop offset.
 *
 * When the app is swiped away mid-run the run dies with it: [onTaskRemoved] posts «توقّف…» with
 * how far it got, so the user knows to open the app and continue.
 */
class RunService : Service() {
    companion object {
        const val CHANNEL_ID = "ngp_memories_runs"
        const val RESULT_CHANNEL_ID = "ngp_memories_results"
        const val NOTIFICATION_ID = 7001
        const val RESULT_NOTIFICATION_ID = 7005
        const val EXTRA_TITLE = "title"
        const val EXTRA_BODY = "body"
        const val EXTRA_CHANNEL_NAME = "channelName"
        const val EXTRA_STOP_LABEL = "stopLabel"
        const val EXTRA_STOPPED_TITLE = "stoppedTitle"
        const val EXTRA_STOPPED_BODY = "stoppedBody"

        /** Set on [MainActivity]'s intent by the «إيقاف» action. */
        const val EXTRA_STOP_REQUEST = "com.ngptechworld.memories.STOP_REQUEST"

        /** Set by [MainActivity]; called on the main thread when the OS times the service out. */
        @Volatile
        var onTimeoutListener: (() -> Unit)? = null

        /** The running service, for progress updates from [MainActivity] (same process). */
        @Volatile
        var current: RunService? = null
    }

    private var title = ""
    private var body = ""
    private var channelName = "NGP Memories"
    private var stopLabel: String? = null
    private var stoppedTitle: String? = null
    private var stoppedBody: String? = null
    private var done = 0
    private var total = 0

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        title = intent?.getStringExtra(EXTRA_TITLE) ?: ""
        body = intent?.getStringExtra(EXTRA_BODY) ?: ""
        channelName = intent?.getStringExtra(EXTRA_CHANNEL_NAME) ?: "NGP Memories"
        stopLabel = intent?.getStringExtra(EXTRA_STOP_LABEL)
        stoppedTitle = intent?.getStringExtra(EXTRA_STOPPED_TITLE)
        stoppedBody = intent?.getStringExtra(EXTRA_STOPPED_BODY)
        done = 0
        total = 0
        current = this
        val notification = buildNotification()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC,
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
        return START_NOT_STICKY
    }

    /** Called on the main thread; Dart throttles it to one call every two seconds. */
    fun update(newBody: String, newDone: Int, newTotal: Int, newStoppedBody: String?) {
        body = newBody
        done = newDone
        total = newTotal
        if (newStoppedBody != null) stoppedBody = newStoppedBody
        if (canNotify()) manager().notify(NOTIFICATION_ID, buildNotification())
    }

    override fun onTimeout(startId: Int, fgsType: Int) {
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
        onTimeoutListener?.invoke()
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        val title = stoppedTitle
        val text = stoppedBody
        if (title != null && text != null && canNotify()) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                manager().createNotificationChannel(
                    NotificationChannel(
                        RESULT_CHANNEL_ID,
                        channelName,
                        NotificationManager.IMPORTANCE_DEFAULT,
                    ),
                )
            }
            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(this, RESULT_CHANNEL_ID)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(this)
            }
            manager().notify(
                RESULT_NOTIFICATION_ID,
                builder
                    .setSmallIcon(R.drawable.ic_notification)
                    .setContentTitle(title)
                    .setContentText(text)
                    .setStyle(Notification.BigTextStyle().bigText(text))
                    .setContentIntent(openApp(stop = false))
                    .setAutoCancel(true)
                    .build(),
            )
        }
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        if (current === this) current = null
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun manager() =
        getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    /** Android 13+ needs POST_NOTIFICATIONS; without it nothing is posted (quietly). */
    private fun canNotify(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED

    private fun openApp(stop: Boolean): PendingIntent {
        val intent = Intent(this, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_NEW_TASK)
        if (stop) intent.putExtra(EXTRA_STOP_REQUEST, true)
        return PendingIntent.getActivity(
            this,
            if (stop) 1 else 0,
            intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }

    private fun buildNotification(): Notification {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager().createNotificationChannel(
                NotificationChannel(CHANNEL_ID, channelName, NotificationManager.IMPORTANCE_LOW),
            )
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        builder
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(title)
            .setContentText(body)
            .setContentIntent(openApp(stop = false))
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
        if (total > 0) builder.setProgress(total, done, false)
        val label = stopLabel
        if (label != null) {
            @Suppress("DEPRECATION")
            builder.addAction(
                Notification.Action.Builder(null, label, openApp(stop = true)).build(),
            )
        }
        return builder.build()
    }
}
