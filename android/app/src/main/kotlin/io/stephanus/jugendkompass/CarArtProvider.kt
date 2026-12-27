package io.stephanus.jugendkompass

import android.content.ContentProvider
import android.content.ContentValues
import android.database.Cursor
import android.net.Uri
import android.os.ParcelFileDescriptor
import java.io.File
import java.io.FileNotFoundException
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest

/**
 * Liefert Titelbilder für Android Auto.
 *
 * Android Auto kann im Menü keine Web-Bilder laden, nur `content://`-Adressen. Die App
 * gibt daher `content://io.stephanus.jugendkompass.carart/img?u=<https-Bild>` an; hier
 * wird das Bild einmal geladen, im Cache abgelegt und als Datei ausgeliefert.
 * Erlaubt sind nur https-Bilder unserer eigenen Server (und YouTube-Vorschaubilder).
 */
class CarArtProvider : ContentProvider() {

    override fun onCreate() = true

    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor {
        val source = uri.getQueryParameter("u") ?: throw FileNotFoundException("no image")
        val url = Uri.parse(source)
        if (url.scheme != "https" || !allowedHost(url.host)) throw FileNotFoundException("not allowed")

        val ctx = context ?: throw FileNotFoundException("no context")
        val dir = File(ctx.cacheDir, "car_art").apply { mkdirs() }
        val file = File(dir, sha1(source))
        if (!file.exists() || file.length() == 0L) {
            try {
                download(source, dir, file)
            } catch (e: FileNotFoundException) {
                // Verkleinerte Fassung nicht verfügbar: Original laden
                if (!source.contains(RENDER)) throw e
                download(source.replace(RENDER, OBJECT).substringBefore('?'), dir, file)
            }
        }
        return ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
    }

    private fun download(source: String, dir: File, target: File) {
        val tmp = File.createTempFile("art", null, dir)
        try {
            val conn = URL(source).openConnection() as HttpURLConnection
            conn.connectTimeout = 8000
            conn.readTimeout = 10000
            conn.instanceFollowRedirects = true
            try {
                if (conn.responseCode !in 200..299) throw FileNotFoundException("http ${conn.responseCode}")
                conn.inputStream.use { input ->
                    tmp.outputStream().use { out ->
                        val buf = ByteArray(16 * 1024)
                        var total = 0L
                        while (true) {
                            val n = input.read(buf)
                            if (n < 0) break
                            total += n
                            if (total > MAX_BYTES) throw FileNotFoundException("too large")
                            out.write(buf, 0, n)
                        }
                    }
                }
            } finally {
                conn.disconnect()
            }
            if (!tmp.renameTo(target)) throw FileNotFoundException("cache")
        } catch (e: FileNotFoundException) {
            throw e
        } catch (e: Exception) {
            throw FileNotFoundException(e.message ?: "download failed")
        } finally {
            tmp.delete()
        }
    }

    private fun allowedHost(host: String?): Boolean {
        val h = host?.lowercase() ?: return false
        return ALLOWED.any { h == it || h.endsWith(".$it") }
    }

    private fun sha1(s: String): String =
        MessageDigest.getInstance("SHA-1").digest(s.toByteArray()).joinToString("") { "%02x".format(it) }

    override fun getType(uri: Uri): String = "image/*"
    override fun query(uri: Uri, projection: Array<String>?, selection: String?, selectionArgs: Array<String>?, sortOrder: String?): Cursor? = null
    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<String>?) = 0
    override fun update(uri: Uri, values: ContentValues?, selection: String?, selectionArgs: Array<String>?) = 0

    companion object {
        private const val RENDER = "/storage/v1/render/image/public/"
        private const val OBJECT = "/storage/v1/object/public/"
        private const val MAX_BYTES = 8L * 1024 * 1024
        private val ALLOWED = listOf("jugendkompass.com", "ytimg.com", "img.youtube.com", "supabase.co")
    }
}
