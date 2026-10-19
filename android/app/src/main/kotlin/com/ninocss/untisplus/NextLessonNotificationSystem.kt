package com.ninocss.untisplus

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject

/** Native AlarmManager-backed scheduler for "next lesson room" reminders. */
object NextLessonNotificationScheduler {
    const val ACTION_SHOW = "com.ninocss.untisplus.NEXT_LESSON_ROOM_NOTIFY"
    const val CHANNEL_ID = "next_lesson_room_channel"
    const val NOTIFICATION_ID = 6

    private const val PREFS_NAME = "untis_next_lesson_notifications"
    private const val SCHEDULES_KEY = "schedules"
    private const val BASE_ID = 1000
    private const val MAX_COUNT = 32

    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    private fun alarmManager(context: Context): AlarmManager? =
        context.getSystemService(AlarmManager::class.java)

    private fun pendingIntentUri(id: Int): Uri =
        Uri.parse("untisplus://next-lesson-room/$id")

    private fun buildBroadcastIntent(context: Context, entry: JSONObject): Intent {
        val id = entry.optInt("id", BASE_ID)
        return Intent(context, NextLessonNotificationReceiver::class.java)
            .setAction(ACTION_SHOW)
            .setData(pendingIntentUri(id))
            .putExtra("id", id)
            .putExtra("room", entry.optString("room"))
            .putExtra("subjectLine", entry.optString("subjectLine"))
            .putExtra("subText", entry.optString("subText"))
            .putExtra("locale", entry.optString("locale", "de"))
            .putExtra("channelName", entry.optString("channelName"))
            .putExtra("channelDesc", entry.optString("channelDesc"))
    }

    private fun cancelById(context: Context, id: Int) {
        val manager = alarmManager(context) ?: return
        val intent = Intent(context, NextLessonNotificationReceiver::class.java)
            .setAction(ACTION_SHOW)
            .setData(pendingIntentUri(id))
        val existing = PendingIntent.getBroadcast(
            context,
            id,
            intent,
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
        )
        if (existing != null) {
            manager.cancel(existing)
            existing.cancel()
        }
    }

    private fun cancelStoredPendingIntents(context: Context) {
        val stored = storedSchedules(context)
        val seenIds = mutableSetOf<Int>()
        for (i in 0 until stored.length()) {
            val id = stored.optJSONObject(i)?.optInt("id", -1) ?: -1
            if (id >= 0 && seenIds.add(id)) {
                cancelById(context, id)
            }
        }
        for (id in BASE_ID until BASE_ID + MAX_COUNT) {
            if (seenIds.add(id)) {
                cancelById(context, id)
            }
        }
    }

    private fun storedSchedules(context: Context): JSONArray = try {
        JSONArray(prefs(context).getString(SCHEDULES_KEY, "[]"))
    } catch (_: Exception) {
        JSONArray()
    }

    private fun scheduleEntry(context: Context, entry: JSONObject): Boolean {
        val triggerAtMs = entry.optLong("triggerAtMs", 0L)
        if (triggerAtMs <= System.currentTimeMillis()) return false

        val manager = alarmManager(context) ?: return false
        val id = entry.optInt("id", BASE_ID)
        val pendingIntent = PendingIntent.getBroadcast(
            context,
            id,
            buildBroadcastIntent(context, entry),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val canExact = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            manager.canScheduleExactAlarms()
        } else {
            true
        }

        if (canExact) {
            manager.setExactAndAllowWhileIdle(
                AlarmManager.RTC_WAKEUP,
                triggerAtMs,
                pendingIntent,
            )
        } else {
            manager.setAndAllowWhileIdle(
                AlarmManager.RTC_WAKEUP,
                triggerAtMs,
                pendingIntent,
            )
        }
        return true
    }

    fun replaceSchedules(context: Context, entries: JSONArray): Boolean {
        cancelStoredPendingIntents(context)
        prefs(context).edit().putString(SCHEDULES_KEY, entries.toString()).commit()
        for (i in 0 until entries.length()) {
            val entry = entries.optJSONObject(i) ?: continue
            scheduleEntry(context, entry)
        }
        return true
    }

    fun scheduleStored(context: Context) {
        val entries = storedSchedules(context)
        for (i in 0 until entries.length()) {
            val entry = entries.optJSONObject(i) ?: continue
            scheduleEntry(context, entry)
        }
    }

    fun cancelAll(context: Context) {
        cancelStoredPendingIntents(context)
        prefs(context).edit().remove(SCHEDULES_KEY).commit()
        val manager = context.getSystemService(NotificationManager::class.java)
        manager?.cancel(NOTIFICATION_ID)
    }
}

/** Receives scheduled room-reminder broadcasts even when the app process is closed. */
class NextLessonNotificationReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != NextLessonNotificationScheduler.ACTION_SHOW) return

        val room = intent.getStringExtra("room")?.takeIf { it.isNotBlank() } ?: return
        val subjectLine = intent.getStringExtra("subjectLine") ?: ""
        val subText = intent.getStringExtra("subText") ?: ""
        val locale = intent.getStringExtra("locale") ?: "de"
        val channelName = intent.getStringExtra("channelName")?.takeIf { it.isNotBlank() }
            ?: when {
                locale.startsWith("en") -> "Next room"
                locale.startsWith("es") -> "Próxima aula"
                locale.startsWith("fr") -> "Prochaine salle"
                else -> "Nächster Raum"
            }
        val channelDesc = intent.getStringExtra("channelDesc")?.takeIf { it.isNotBlank() }
            ?: when {
                locale.startsWith("en") ->
                    "Reminders 30 and 5 minutes before your next lesson with a prominent room display."
                locale.startsWith("es") ->
                    "Avisos 30 y 5 minutos antes de la siguiente clase con el aula destacada."
                locale.startsWith("fr") ->
                    "Rappels 30 et 5 minutes avant le prochain cours avec affichage agrandi de la salle."
                else ->
                    "Erinnerungen 30 und 5 Minuten vor der nächsten Stunde mit großer Raumanzeige."
            }

        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                NextLessonNotificationScheduler.CHANNEL_ID,
                channelName,
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = channelDesc
            }
            manager.createNotificationChannel(channel)
        }

        val openAppIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_NEW_TASK
            putExtra(NativeChannelContract.ACTION_ID, "open_timetable")
        }
        val contentIntent = PendingIntent.getActivity(
            context,
            NextLessonNotificationScheduler.NOTIFICATION_ID,
            openAppIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val builder = Notification.Builder(context, NextLessonNotificationScheduler.CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(room)
            .setContentText(subjectLine)
            .setSubText(subText)
            .setAutoCancel(true)
            .setCategory(Notification.CATEGORY_EVENT)
            .setContentIntent(contentIntent)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            val views = RemoteViews(context.packageName, R.layout.notification_next_lesson_room).apply {
                setTextViewText(R.id.next_lesson_room_text, room)
                setTextViewText(R.id.next_lesson_subject_text, subjectLine)
            }
            builder
                .setCustomContentView(views)
                .setCustomBigContentView(views)
                .setStyle(Notification.DecoratedCustomViewStyle())
        }

        manager.notify(NextLessonNotificationScheduler.NOTIFICATION_ID, builder.build())
    }
}
