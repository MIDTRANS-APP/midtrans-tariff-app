package com.midtrans.midtrans_tariff

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Notification
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import java.util.Locale

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createAlertsChannel()
    }

    // MIDTRANS announcements: heads-up, sound, vibration, shown on the lock screen.
    // FCM uses it for every notification (default_notification_channel_id in the manifest).
    private fun createAlertsChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val ar = Locale.getDefault().language == "ar"
        val channel = NotificationChannel(
            "alerts",
            if (ar) "تنبيهات MIDTRANS" else "MIDTRANS alerts",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = if (ar) "تحديثات التعرفة والعروض من MIDTRANS" else "Tariff updates and offers from MIDTRANS"
            enableVibration(true)
            enableLights(true)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            setSound(
                RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION),
                AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_NOTIFICATION).build(),
            )
        }
        getSystemService(NotificationManager::class.java)?.createNotificationChannel(channel)
    }
}
