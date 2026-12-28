package com.nakamadevs.atode

import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.UUID
import org.json.JSONObject

/**
 * The files of the shares that Dart did not save yet (GH-169 spec). Dart
 * reads [folder] on start and on resume, and deletes each file after the
 * save. So a share stays when Android makes the activity again or ends the
 * process. The format is the one of the iOS inbox (GH-19 spec, decision 4).
 */
internal class ShareInbox(private val folder: File) {
    /** Writes [item] to the disk. Returns false when that failed. */
    fun write(item: SharedItem): Boolean {
        // Dart skips a name that starts with a dot. The rename makes the
        // share visible only when the file is complete.
        val temporary = File(folder, ".share.tmp")
        return try {
            folder.mkdirs()
            FileOutputStream(temporary).use {
                it.write(json(item).toByteArray())
                it.fd.sync()
            }
            temporary.renameTo(File(folder, "${UUID.randomUUID()}.json"))
        } catch (error: IOException) {
            false
        }
    }

    private fun json(item: SharedItem): String = JSONObject()
        .put("v", 1)
        .put("text", item.text ?: JSONObject.NULL)
        .put("url", item.url ?: JSONObject.NULL)
        .put("subject", item.subject ?: JSONObject.NULL)
        .put("at", now())
        .toString()

    /** The time in UTC. Dart sorts the shares by this text. */
    private fun now(): String =
        SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.ROOT)
            .apply { timeZone = TimeZone.getTimeZone("UTC") }
            .format(Date())
}
