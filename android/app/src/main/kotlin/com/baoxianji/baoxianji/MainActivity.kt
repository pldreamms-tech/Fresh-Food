package com.baoxianji.baoxianji

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.NotificationManagerCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val calendarBridge by lazy { CalendarBridge(this) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.baoxianji/system")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "areNotificationsEnabled" -> {
                        result.success(
                            NotificationManagerCompat.from(this).areNotificationsEnabled(),
                        )
                    }
                    "openNotificationSettings" -> result.success(openNotificationSettings())
                    "upsertCalendarEvent" -> {
                        val args = call.arguments as Map<*, *>
                        result.success(
                            calendarBridge.upsert(
                                args["syncId"] as String,
                                args["title"] as String,
                                args["description"] as String,
                                (args["startMillis"] as Number).toLong(),
                                (args["repeatDays"] as? Number)?.toInt() ?: 0,
                            ),
                        )
                    }
                    "dropRepeatingCalendarEvent" -> {
                        val args = call.arguments as Map<*, *>
                        result.success(calendarBridge.dropRepeating(args["syncId"] as String))
                    }
                    "deleteCalendarEvent" -> {
                        val args = call.arguments as Map<*, *>
                        result.success(calendarBridge.delete(args["syncId"] as String))
                    }
                    "deleteAllCalendarEvents" -> result.success(calendarBridge.deleteAllOwned())
                    "deleteExpiredCalendarTests" -> result.success(calendarBridge.deleteExpiredTests())
                    else -> result.notImplemented()
                }
            }
    }

    private fun openNotificationSettings(): Boolean {
        val pkg = packageName
        val uid = applicationInfo.uid
        val standard = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
            putExtra(Settings.EXTRA_APP_PACKAGE, pkg)
            putExtra(Settings.EXTRA_CHANNEL_ID, "baoxianji_expiry")
            putExtra("app_package", pkg)
            putExtra("app_uid", uid)
        }
        val details = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
            data = Uri.parse("package:$pkg")
        }
        val maker = Build.MANUFACTURER.lowercase()
        val order = when {
            maker.contains("xiaomi") || maker.contains("redmi") || maker.contains("poco") ->
                listOf(miuiNotificationIntent(pkg, uid), standard, details)
            maker.contains("honor") || maker.contains("huawei") ->
                listOf(honorNotificationIntent(), huaweiNotificationIntent(), standard, details)
            else -> listOf(standard, details)
        }
        for (intent in order) {
            if (startQuietly(intent)) return true
        }
        return false
    }

    private fun miuiNotificationIntent(pkg: String, uid: Int): Intent {
        return Intent("android.settings.APP_NOTIFICATION_SETTINGS").apply {
            putExtra("android.provider.extra.APP_PACKAGE", pkg)
            putExtra("app_package", pkg)
            putExtra("app_uid", uid)
        }
    }

    private fun honorNotificationIntent(): Intent {
        return Intent().setClassName(
            "com.hihonor.systemmanager",
            "com.hihonor.notificationmanager.ui.NotificationManagementActivity",
        )
    }

    private fun huaweiNotificationIntent(): Intent {
        return Intent().setClassName(
            "com.huawei.systemmanager",
            "com.huawei.notificationmanager.ui.NotificationManagmentActivity",
        )
    }

    private fun startQuietly(intent: Intent): Boolean {
        return try {
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }
}
