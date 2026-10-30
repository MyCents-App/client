package com.mycents.mycents

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // The channel the backend's pushes name (app/services/push.py). It
        // must exist before the first push arrives, or FCM files it under a
        // generic "Miscellaneous" channel that only shows in the tray, with
        // no heads-up banner. Creating an existing channel is a no-op.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                "mycents_default",
                "Shared expenses",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply { description = "When someone shares, accepts or declines an item." }
            getSystemService(NotificationManager::class.java)
                .createNotificationChannel(channel)
        }
    }
}
