package icu.lazyxi.hivecast

import android.app.*
import android.content.*
import android.content.pm.ServiceInfo
import android.os.*

class ProjectionStoppedReceiver : BroadcastReceiver() {
    companion object {
        var notifyFlutter: ((String) -> Unit)? = null
    }
    override fun onReceive(context: Context, intent: Intent) {
        intent.getStringExtra("streamId")?.let { notifyFlutter?.invoke(it) }
    }
}

class ProjectionService : Service() {
    override fun onBind(intent: Intent?) = null

    @Suppress("DEPRECATION")
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val ready = intent?.getParcelableExtra<ResultReceiver>("ready")
        try {
            val builder = if (Build.VERSION.SDK_INT >= 26) {
                val channel = NotificationChannel("projection", "屏幕共享", NotificationManager.IMPORTANCE_LOW)
                getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
                Notification.Builder(this, channel.id)
            } else Notification.Builder(this)
            val open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            val notification = builder.setSmallIcon(android.R.drawable.ic_menu_share)
                .setContentTitle("HiveCast 正在共享屏幕").setContentText("点按返回房间")
                .setContentIntent(open).setOngoing(true).build()
            if (Build.VERSION.SDK_INT >= 29) {
                startForeground(1, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION)
            } else startForeground(1, notification)
            ready?.send(1, null)
        } catch (e: Exception) {
            ready?.send(0, Bundle().apply { putString("error", e.localizedMessage) })
            stopSelf(startId)
        }
        return START_NOT_STICKY
    }
}
