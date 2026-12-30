package com.hamadacapoo.buildapp

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat

/** Keeps the process alive and shows what the app is doing. */
class BuildWatchService : Service() {
    companion object {
        private const val WATCH = "build_watch"
        private const val ALERTS = "build_alerts"
        private const val ID = 4711
        private var running = false
        private var title = "Build App"
        private var body = ""

        fun start(context: Context, t: String, b: String) {
            title = t
            body = b
            val intent = Intent(context, BuildWatchService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        // notify() works from the background; restarting the service may not.
        fun update(context: Context, t: String, b: String) {
            title = t
            body = b
            if (running) manager(context).notify(ID, build(context, WATCH, t, b, true))
        }

        fun alert(context: Context, t: String, b: String) {
            channels(context)
            manager(context).notify(t.hashCode(), build(context, ALERTS, t, b, false))
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, BuildWatchService::class.java))
        }

        private fun manager(c: Context) = c.getSystemService(NotificationManager::class.java)

        private fun channels(c: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            manager(c).createNotificationChannel(
                NotificationChannel(WATCH, "المتابعة في الخلفية", NotificationManager.IMPORTANCE_LOW))
            manager(c).createNotificationChannel(
                NotificationChannel(ALERTS, "نتيجة البناء", NotificationManager.IMPORTANCE_DEFAULT))
        }

        private fun appIcon(c: Context): Bitmap {
            val drawable = c.packageManager.getApplicationIcon(c.packageName)
            val bitmap = Bitmap.createBitmap(192, 192, Bitmap.Config.ARGB_8888)
            drawable.setBounds(0, 0, 192, 192)
            drawable.draw(Canvas(bitmap))
            return bitmap
        }

        private fun build(c: Context, channel: String, t: String, b: String, ongoing: Boolean): Notification {
            val open = PendingIntent.getActivity(
                c, 0,
                Intent(c, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            return NotificationCompat.Builder(c, channel)
                .setSmallIcon(R.drawable.ic_stat_build)
                .setLargeIcon(appIcon(c))
                .setColor(0xFF800020.toInt())
                .setContentTitle(t)
                .setContentText(b)
                .setStyle(NotificationCompat.BigTextStyle().bigText(b))
                .setOngoing(ongoing)
                .setAutoCancel(!ongoing)
                .setOnlyAlertOnce(true)
                .setContentIntent(open)
                .build()
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        channels(this)
        startForeground(ID, build(this, WATCH, title, body, true))
        running = true
        // Dart logic cannot be rebuilt by a service restart, so do not pretend.
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        running = false
        super.onDestroy()
    }
}
