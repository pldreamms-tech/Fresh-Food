package com.baoxianji.baoxianji

import android.Manifest
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.CalendarContract
import androidx.core.content.ContextCompat
import org.json.JSONObject
import java.util.TimeZone

/**
 * Owns one local calendar named 保鲜记 and writes alarm-backed events only there.
 * Events on any other calendar are never edited, except leftovers this app created
 * in an earlier version, which are removed and recreated here.
 */
class CalendarBridge(private val activity: MainActivity) {
    fun upsert(syncId: String, title: String, description: String, startMillis: Long, repeatDays: Int = 0): Map<String, Any?> {
        val denied = ensurePermission()
        if (denied != null) return denied
        return try {
            val calendarId = ensureOwnCalendar() ?: return fail("no-calendar")
            val eventId = placeEvent(calendarId, syncId, title, description, startMillis, repeatDays) ?: return fail("failed")
            val reminded = try {
                replaceReminders(eventId)
            } catch (_: Exception) {
                false
            }
            if (!reminded) {
                abandon(syncId, eventId)
                return fail("failed")
            }
            val alarmed = try {
                writeAlarmProperty(eventId)
            } catch (_: Exception) {
                false
            }
            if (!alarmed) {
                abandon(syncId, eventId)
                return fail("failed")
            }
            remember(syncId, eventId)
            mapOf("ok" to true, "eventId" to eventId)
        } catch (_: SecurityException) {
            fail("denied")
        } catch (_: Exception) {
            fail("failed")
        }
    }

    fun dropRepeating(syncId: String): Map<String, Any?> {
        val denied = ensurePermission()
        if (denied != null) return denied
        return try {
            for (id in eventIdsFor(syncId)) {
                if (eventHasRule(id)) deleteEvent(id)
            }
            if (eventIdsFor(syncId).isEmpty()) forget(syncId)
            mapOf("ok" to true)
        } catch (_: SecurityException) {
            fail("denied")
        } catch (_: Exception) {
            fail("failed")
        }
    }

    fun delete(syncId: String): Map<String, Any?> {
        val denied = ensurePermission()
        if (denied != null) return denied
        return try {
            for (id in eventIdsFor(syncId)) {
                deleteEvent(id)
            }
            forget(syncId)
            mapOf("ok" to true)
        } catch (_: SecurityException) {
            fail("denied")
        } catch (_: Exception) {
            fail("failed")
        }
    }

    fun deleteAllOwned(): Map<String, Any?> {
        val denied = ensurePermission()
        if (denied != null) return denied
        return try {
            val ids = mutableSetOf<Long>()
            ids.addAll(taggedEventIds(null))
            ensureOwnCalendar()?.let { ids.addAll(eventsOnCalendar(it)) }
            for (id in ids) {
                deleteEvent(id)
            }
            activity.getSharedPreferences(prefName, Context.MODE_PRIVATE).edit().clear().apply()
            mapOf("ok" to true)
        } catch (_: SecurityException) {
            fail("denied")
        } catch (_: Exception) {
            fail("failed")
        }
    }

    fun deleteExpiredTests(): Map<String, Any?> {
        val denied = ensurePermission()
        if (denied != null) return mapOf("ok" to true)
        return try {
            val now = System.currentTimeMillis()
            for (id in eventIdsFor(testSyncId)) {
                val end = eventEnd(id)
                if (end in 1 until now) deleteEvent(id)
            }
            if (eventIdsFor(testSyncId).isEmpty()) forget(testSyncId)
            mapOf("ok" to true)
        } catch (_: Exception) {
            mapOf("ok" to true)
        }
    }

    private fun placeEvent(
        calendarId: Long,
        syncId: String,
        title: String,
        description: String,
        startMillis: Long,
        repeatDays: Int,
    ): Long? {
        for (id in eventIdsFor(syncId)) {
            deleteEvent(id)
        }
        forget(syncId)
        return insertEvent(eventValues(calendarId, title, description, startMillis, syncId, repeatDays))
    }

    private fun insertEvent(values: ContentValues): Long? {
        val uri = activity.contentResolver.insert(asSyncAdapter(CalendarContract.Events.CONTENT_URI), values)
            ?: return null
        return ContentUris.parseId(uri)
    }

    private fun ensureOwnCalendar(): Long? {
        findOwnCalendar()?.let { return it }
        val zone = TimeZone.getDefault().getID()
        val values = ContentValues().apply {
            put(CalendarContract.Calendars.ACCOUNT_NAME, accountName)
            put(CalendarContract.Calendars.ACCOUNT_TYPE, CalendarContract.ACCOUNT_TYPE_LOCAL)
            put(CalendarContract.Calendars.NAME, accountName)
            put(CalendarContract.Calendars.CALENDAR_DISPLAY_NAME, displayName)
            put(CalendarContract.Calendars.CALENDAR_COLOR, calendarColor)
            put(CalendarContract.Calendars.CALENDAR_ACCESS_LEVEL, CalendarContract.Calendars.CAL_ACCESS_OWNER)
            put(CalendarContract.Calendars.OWNER_ACCOUNT, accountName)
            put(CalendarContract.Calendars.VISIBLE, 1)
            put(CalendarContract.Calendars.SYNC_EVENTS, 1)
            put(CalendarContract.Calendars.CALENDAR_TIME_ZONE, zone)
        }
        val uri = activity.contentResolver.insert(asSyncAdapter(CalendarContract.Calendars.CONTENT_URI), values) ?: return null
        return ContentUris.parseId(uri)
    }

    private fun findOwnCalendar(): Long? {
        val projection = arrayOf(CalendarContract.Calendars._ID)
        val selection = "${CalendarContract.Calendars.ACCOUNT_NAME}=? AND ${CalendarContract.Calendars.ACCOUNT_TYPE}=?"
        val args = arrayOf(accountName, CalendarContract.ACCOUNT_TYPE_LOCAL)
        for (uri in listOf(asSyncAdapter(CalendarContract.Calendars.CONTENT_URI), CalendarContract.Calendars.CONTENT_URI)) {
            val cursor = activity.contentResolver.query(uri, projection, selection, args, null) ?: continue
            cursor.use {
                if (it.moveToFirst()) return it.getLong(0)
            }
        }
        return null
    }

    private fun replaceReminders(eventId: Long): Boolean {
        val selection = "${CalendarContract.Reminders.EVENT_ID}=?"
        val args = arrayOf(eventId.toString())
        try {
            activity.contentResolver.delete(asSyncAdapter(CalendarContract.Reminders.CONTENT_URI), selection, args)
        } catch (_: Exception) {
        }
        try {
            activity.contentResolver.delete(CalendarContract.Reminders.CONTENT_URI, selection, args)
        } catch (_: Exception) {
        }
        if (!insertReminder(eventId, CalendarContract.Reminders.METHOD_ALERT)) return false
        try {
            insertReminder(eventId, CalendarContract.Reminders.METHOD_ALARM)
        } catch (_: Exception) {
        }
        return true
    }

    private fun insertReminder(eventId: Long, method: Int): Boolean {
        val values = ContentValues().apply {
            put(CalendarContract.Reminders.EVENT_ID, eventId)
            put(CalendarContract.Reminders.MINUTES, 0)
            put(CalendarContract.Reminders.METHOD, method)
        }
        val inserted = activity.contentResolver.insert(asSyncAdapter(CalendarContract.Reminders.CONTENT_URI), values)
            ?: activity.contentResolver.insert(CalendarContract.Reminders.CONTENT_URI, values)
        return inserted != null
    }

    private fun writeAlarmProperty(eventId: Long): Boolean {
        val selection = "${CalendarContract.ExtendedProperties.EVENT_ID}=? AND ${CalendarContract.ExtendedProperties.NAME}=?"
        val args = arrayOf(eventId.toString(), agendaInfo)
        try {
            activity.contentResolver.delete(asSyncAdapter(CalendarContract.ExtendedProperties.CONTENT_URI), selection, args)
        } catch (_: Exception) {
        }
        val values = ContentValues().apply {
            put(CalendarContract.ExtendedProperties.EVENT_ID, eventId)
            put(CalendarContract.ExtendedProperties.NAME, agendaInfo)
            put(CalendarContract.ExtendedProperties.VALUE, JSONObject().put("need_alarm", true).toString())
        }
        val inserted = activity.contentResolver.insert(asSyncAdapter(CalendarContract.ExtendedProperties.CONTENT_URI), values)
        return inserted != null
    }

    private fun eventValues(
        calendarId: Long,
        title: String,
        description: String,
        startMillis: Long,
        syncId: String,
        repeatDays: Int,
    ): ContentValues {
        val zone = TimeZone.getDefault().getID()
        return ContentValues().apply {
            put(CalendarContract.Events.CALENDAR_ID, calendarId)
            put(CalendarContract.Events.TITLE, title)
            put(CalendarContract.Events.DESCRIPTION, description)
            put(CalendarContract.Events.DTSTART, startMillis)
            put(CalendarContract.Events.EVENT_TIMEZONE, zone)
            put(CalendarContract.Events.EVENT_END_TIMEZONE, zone)
            put(CalendarContract.Events.ALL_DAY, 0)
            put(CalendarContract.Events.HAS_ALARM, 1)
            put(CalendarContract.Events.HAS_EXTENDED_PROPERTIES, 1)
            put(CalendarContract.Events.STATUS, CalendarContract.Events.STATUS_CONFIRMED)
            put(CalendarContract.Events.AVAILABILITY, CalendarContract.Events.AVAILABILITY_FREE)
            put(CalendarContract.Events.CUSTOM_APP_PACKAGE, activity.packageName)
            put(CalendarContract.Events.CUSTOM_APP_URI, "$uriPrefix$syncId")
            if (repeatDays > 0) {
                put(CalendarContract.Events.RRULE, "FREQ=DAILY;INTERVAL=$repeatDays")
                put(CalendarContract.Events.DURATION, "PT30M")
            } else {
                put(CalendarContract.Events.DTEND, startMillis + 30 * 60 * 1000)
            }
        }
    }

    private fun eventHasRule(id: Long): Boolean {
        val cursor = activity.contentResolver.query(
            ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, id),
            arrayOf(CalendarContract.Events.RRULE),
            null,
            null,
            null,
        ) ?: return false
        cursor.use {
            if (!it.moveToFirst()) return false
            val index = it.getColumnIndex(CalendarContract.Events.RRULE)
            if (index < 0 || it.isNull(index)) return false
            return it.getString(index).isNotBlank()
        }
    }

    private fun eventIdsFor(syncId: String): List<Long> {
        val ids = taggedEventIds(syncId).toMutableSet()
        remembered(syncId)?.let { ids.add(it) }
        return ids.filter { eventCalendarId(it) != null }
    }

    private fun taggedEventIds(syncId: String?): List<Long> {
        val ids = mutableSetOf<Long>()
        val propertySelection = if (syncId == null) {
            "${CalendarContract.ExtendedProperties.NAME}=?"
        } else {
            "${CalendarContract.ExtendedProperties.NAME}=? AND ${CalendarContract.ExtendedProperties.VALUE}=?"
        }
        val propertyArgs = if (syncId == null) arrayOf(propertyName) else arrayOf(propertyName, syncId)
        val props = activity.contentResolver.query(
            CalendarContract.ExtendedProperties.CONTENT_URI,
            arrayOf(CalendarContract.ExtendedProperties.EVENT_ID),
            propertySelection,
            propertyArgs,
            null,
        )
        props?.use {
            val index = it.getColumnIndex(CalendarContract.ExtendedProperties.EVENT_ID)
            while (it.moveToNext()) {
                if (index >= 0) ids.add(it.getLong(index))
            }
        }
        val uriSelection = if (syncId == null) {
            "${CalendarContract.Events.CUSTOM_APP_URI} LIKE ?"
        } else {
            "${CalendarContract.Events.CUSTOM_APP_URI}=?"
        }
        val uriArgs = if (syncId == null) arrayOf("$uriPrefix%") else arrayOf("$uriPrefix$syncId")
        val marked = activity.contentResolver.query(
            CalendarContract.Events.CONTENT_URI,
            arrayOf(CalendarContract.Events._ID),
            uriSelection,
            uriArgs,
            null,
        )
        marked?.use {
            val index = it.getColumnIndex(CalendarContract.Events._ID)
            while (it.moveToNext()) {
                if (index >= 0) ids.add(it.getLong(index))
            }
        }
        return ids.toList()
    }

    private fun eventsOnCalendar(calendarId: Long): List<Long> {
        val ids = mutableSetOf<Long>()
        for (uri in listOf(asSyncAdapter(CalendarContract.Events.CONTENT_URI), CalendarContract.Events.CONTENT_URI)) {
            val cursor = activity.contentResolver.query(
                uri,
                arrayOf(CalendarContract.Events._ID),
                "${CalendarContract.Events.CALENDAR_ID}=?",
                arrayOf(calendarId.toString()),
                null,
            ) ?: continue
            cursor.use {
                val index = it.getColumnIndex(CalendarContract.Events._ID)
                while (it.moveToNext()) {
                    if (index >= 0) ids.add(it.getLong(index))
                }
            }
        }
        return ids.toList()
    }

    private fun eventCalendarId(id: Long): Long? {
        val cursor = activity.contentResolver.query(
            ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, id),
            arrayOf(CalendarContract.Events.CALENDAR_ID, CalendarContract.Events.DELETED),
            null,
            null,
            null,
        ) ?: return null
        cursor.use {
            if (!it.moveToFirst()) return null
            val deletedIndex = it.getColumnIndex(CalendarContract.Events.DELETED)
            if (deletedIndex >= 0 && !it.isNull(deletedIndex) && it.getInt(deletedIndex) == 1) return null
            val calendarIndex = it.getColumnIndex(CalendarContract.Events.CALENDAR_ID)
            if (calendarIndex < 0 || it.isNull(calendarIndex)) return null
            return it.getLong(calendarIndex)
        }
    }

    private fun eventEnd(id: Long): Long {
        val cursor = activity.contentResolver.query(
            ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, id),
            arrayOf(CalendarContract.Events.DTEND),
            null,
            null,
            null,
        )
        cursor?.use {
            val index = it.getColumnIndex(CalendarContract.Events.DTEND)
            if (it.moveToFirst() && index >= 0 && !it.isNull(index)) return it.getLong(index)
        }
        return 0L
    }

    private fun deleteEvent(id: Long) {
        val uri = ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, id)
        try {
            activity.contentResolver.delete(asSyncAdapter(uri), null, null)
        } catch (_: Exception) {
        }
        try {
            activity.contentResolver.delete(uri, null, null)
        } catch (_: Exception) {
        }
    }

    private fun abandon(syncId: String, eventId: Long) {
        deleteEvent(eventId)
        forget(syncId)
    }

    private fun remember(syncId: String, eventId: Long) {
        activity.getSharedPreferences(prefName, Context.MODE_PRIVATE).edit().putLong(syncId, eventId).apply()
    }

    private fun remembered(syncId: String): Long? {
        val prefs = activity.getSharedPreferences(prefName, Context.MODE_PRIVATE)
        if (!prefs.contains(syncId)) return null
        val id = prefs.getLong(syncId, -1L)
        return if (id > 0L) id else null
    }

    private fun forget(syncId: String) {
        activity.getSharedPreferences(prefName, Context.MODE_PRIVATE).edit().remove(syncId).apply()
    }

    private fun asSyncAdapter(uri: Uri): Uri {
        return uri.buildUpon()
            .appendQueryParameter(CalendarContract.CALLER_IS_SYNCADAPTER, "true")
            .appendQueryParameter(CalendarContract.Calendars.ACCOUNT_NAME, accountName)
            .appendQueryParameter(CalendarContract.Calendars.ACCOUNT_TYPE, CalendarContract.ACCOUNT_TYPE_LOCAL)
            .build()
    }

    private fun ensurePermission(): Map<String, Any?>? {
        val read = ContextCompat.checkSelfPermission(activity, Manifest.permission.READ_CALENDAR)
        val write = ContextCompat.checkSelfPermission(activity, Manifest.permission.WRITE_CALENDAR)
        if (read == PackageManager.PERMISSION_GRANTED && write == PackageManager.PERMISSION_GRANTED) return null
        return fail("denied")
    }

    private fun fail(reason: String) = mapOf("ok" to false, "reason" to reason)

    companion object {
        const val accountName = "com.baoxianji.baoxianji"
        const val displayName = "保鲜记"
        const val propertyName = "baoxianji_food"
        const val agendaInfo = "agenda_info"
        const val testSyncId = "__test__"
        const val uriPrefix = "baoxianji://food/"
        const val prefName = "baoxianji_calendar_ids"
        const val calendarColor = 0xFFE36B43.toInt()
    }
}
