package com.bereket.kiko.recordings

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.database.Cursor
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.util.Log
import android.webkit.MimeTypeMap
import androidx.activity.ComponentActivity
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.contract.ActivityResultContracts
import androidx.annotation.RequiresApi
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import com.bereket.kiko.pigeon.RecordingFile
import com.bereket.kiko.pigeon.RecordingFilesApi
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.Executors

private const val TAG = "RecordingFilesApiImpl"
private const val PREFS_NAME = "kiko_recording_prefs"
private const val KEY_FOLDER_URI = "recordings_folder_uri"
private const val LEAD_RECORDINGS_DIR = "lead_recordings"

/** Cap MediaMetadataRetriever probes per scan so OEM trees cannot ANR. */
private const val MAX_DURATION_PROBES_PER_SCAN = 24

/**
 * Discovers OEM call recordings via MediaStore (works across devices) and
 * optionally merges a user-selected SAF folder for obscure paths.
 */
class RecordingFilesApiImpl(private val context: Context) : RecordingFilesApi {

    private val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioExecutor = Executors.newSingleThreadExecutor { r ->
        Thread(r, "kiko-recordings-io").apply { isDaemon = true }
    }

    /** Remaining duration probes for the in-flight scan (background thread only). */
    private var durationProbesRemaining = MAX_DURATION_PROBES_PER_SCAN

    private var folderPickerLauncher: ActivityResultLauncher<Uri?>? = null
    private var pendingPickCallback: ((Result<String?>) -> Unit)? = null

    /**
     * Bind the SAF folder picker to an Activity. Must be called from
     * [com.bereket.kiko.bridge.KikoApplication.registerActivityHandlers].
     */
    fun attachActivity(activity: ComponentActivity) {
        folderPickerLauncher = activity.activityResultRegistry.register(
            "kiko_recordings_folder_picker",
            ActivityResultContracts.OpenDocumentTree(),
        ) { uri ->
            val callback = pendingPickCallback
            pendingPickCallback = null
            if (uri == null) {
                callback?.invoke(Result.success(null))
                return@register
            }
            try {
                val flags = Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                context.contentResolver.takePersistableUriPermission(uri, flags)
            } catch (e: SecurityException) {
                Log.w(TAG, "Could not take persistable URI permission: ${e.message}")
            }
            setRecordingsFolderUri(uri.toString())
            callback?.invoke(Result.success(uri.toString()))
        }
    }

    // ── RecordingFilesApi implementation ──────────────────────────────────────

    override fun setRecordingsFolderUri(uri: String) {
        prefs.edit().putString(KEY_FOLDER_URI, uri).apply()
        Log.d(TAG, "Recordings folder URI saved: $uri")
    }

    override fun getRecordingsFolderUri(): String? =
        prefs.getString(KEY_FOLDER_URI, null)

    override fun pickRecordingsFolder(callback: (Result<String?>) -> Unit) {
        val launcher = folderPickerLauncher
        if (launcher == null) {
            callback(
                Result.failure(
                    IllegalStateException("Folder picker not ready — Activity not attached"),
                ),
            )
            return
        }
        if (pendingPickCallback != null) {
            callback(
                Result.failure(
                    IllegalStateException("Another folder pick is already in progress"),
                ),
            )
            return
        }
        pendingPickCallback = callback
        try {
            launcher.launch(null)
        } catch (e: Exception) {
            pendingPickCallback = null
            callback(Result.failure(e))
        }
    }

    @RequiresApi(Build.VERSION_CODES.Q)
    override fun getRecordingsSince(
        sinceTimestampMs: Long,
        callback: (Result<List<RecordingFile>>) -> Unit,
    ) {
        // MediaStore / SAF walk + duration probes must not run on the UI thread
        // or Android shows "Kiko isn't responding".
        ioExecutor.execute {
            val result = try {
                Result.success(queryAllRecordingsSince(sinceTimestampMs))
            } catch (e: Exception) {
                Log.e(TAG, "getRecordingsSince failed: ${e.message}", e)
                Result.failure(e)
            }
            mainHandler.post { callback(result) }
        }
    }

    override fun importRecordingToLeadStorage(
        sourceUri: String,
        leadId: String,
        fileKey: String,
        callback: (Result<String?>) -> Unit,
    ) {
        ioExecutor.execute {
            val result = try {
                Result.success(copyToLeadStorage(sourceUri, leadId, fileKey))
            } catch (e: Exception) {
                Log.e(TAG, "importRecordingToLeadStorage failed: ${e.message}", e)
                Result.success(null)
            }
            mainHandler.post { callback(result) }
        }
    }

    override fun deleteLeadRecordings(leadId: String) {
        try {
            val dir = leadRecordingsDir(leadId)
            if (dir.exists()) {
                dir.deleteRecursively()
                Log.d(TAG, "Deleted locked recordings for lead $leadId")
            }
        } catch (e: Exception) {
            Log.w(TAG, "deleteLeadRecordings failed: ${e.message}")
        }
    }

    override fun openRecording(uriOrPath: String, callback: (Result<Unit>) -> Unit) {
        try {
            val playUri = resolvePlayableUri(uriOrPath)
            val mime = guessMime(uriOrPath)
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(playUri, mime)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            context.startActivity(intent)
            callback(Result.success(Unit))
        } catch (e: Exception) {
            Log.e(TAG, "openRecording failed: ${e.message}", e)
            callback(Result.failure(e))
        }
    }

    // ── Locked lead storage ───────────────────────────────────────────────────

    /**
     * App-private directory — other apps cannot browse or delete these files
     * without root. Playback uses FileProvider with a temporary read grant.
     */
    private fun leadRecordingsDir(leadId: String): File {
        val safeLeadId = leadId.replace(Regex("[^A-Za-z0-9_-]"), "_")
        return File(context.filesDir, "$LEAD_RECORDINGS_DIR/$safeLeadId")
    }

    private fun copyToLeadStorage(sourceUri: String, leadId: String, fileKey: String): String? {
        val uri = Uri.parse(sourceUri)
        val dir = leadRecordingsDir(leadId)
        if (!dir.exists() && !dir.mkdirs()) {
            Log.e(TAG, "Could not create lead recordings dir: ${dir.absolutePath}")
            return null
        }

        val ext = extensionFor(uri, sourceUri)
        val safeKey = fileKey
            .replace(Regex("[^A-Za-z0-9._-]"), "_")
            .take(120)
            .ifEmpty { "rec_${System.currentTimeMillis()}" }
        val dest = File(dir, "$safeKey$ext")

        // Idempotent: reuse existing copy for the same key.
        if (dest.exists() && dest.length() > 0L) {
            return dest.absolutePath
        }

        val input = context.contentResolver.openInputStream(uri)
            ?: run {
                // Fall back for file:// / absolute paths.
                val asFile = when {
                    sourceUri.startsWith("file://") -> File(Uri.parse(sourceUri).path!!)
                    sourceUri.startsWith("/") -> File(sourceUri)
                    else -> null
                }
                asFile?.inputStream()
            }
            ?: return null

        input.use { src ->
            FileOutputStream(dest).use { out ->
                src.copyTo(out)
            }
        }

        if (dest.length() <= 0L) {
            dest.delete()
            return null
        }

        Log.d(TAG, "Imported recording → ${dest.absolutePath} (${dest.length()} bytes)")
        return dest.absolutePath
    }

    private fun resolvePlayableUri(uriOrPath: String): Uri {
        return when {
            uriOrPath.startsWith("content://") -> Uri.parse(uriOrPath)
            uriOrPath.startsWith("file://") -> {
                val file = File(Uri.parse(uriOrPath).path!!)
                fileProviderUri(file)
            }
            uriOrPath.startsWith("/") -> fileProviderUri(File(uriOrPath))
            else -> Uri.parse(uriOrPath)
        }
    }

    private fun fileProviderUri(file: File): Uri {
        val authority = "${context.packageName}.lead_recordings"
        return FileProvider.getUriForFile(context, authority, file)
    }

    private fun extensionFor(uri: Uri, sourceUri: String): String {
        val fromName = sourceUri.substringAfterLast('/', missingDelimiterValue = "")
            .substringAfterLast('.', missingDelimiterValue = "")
            .lowercase()
        if (fromName in setOf("m4a", "amr", "mp3", "aac", "wav", "ogg", "3gp", "flac")) {
            return ".$fromName"
        }
        val mime = context.contentResolver.getType(uri)
        val mapped = mime?.let { MimeTypeMap.getSingleton().getExtensionFromMimeType(it) }
        return if (!mapped.isNullOrBlank()) ".$mapped" else ".m4a"
    }

    private fun guessMime(uriOrPath: String): String {
        if (uriOrPath.startsWith("content://")) {
            return context.contentResolver.getType(Uri.parse(uriOrPath)) ?: "audio/*"
        }
        val ext = uriOrPath.substringAfterLast('.', missingDelimiterValue = "").lowercase()
        return MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext) ?: "audio/*"
    }

    // ── Discovery ─────────────────────────────────────────────────────────────

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun queryAllRecordingsSince(sinceTimestampMs: Long): List<RecordingFile> {
        durationProbesRemaining = MAX_DURATION_PROBES_PER_SCAN
        val byUri = LinkedHashMap<String, RecordingFile>()

        if (hasAudioPermission()) {
            for (file in queryMediaStore(sinceTimestampMs)) {
                byUri[file.uri] = file
            }
        } else {
            Log.d(TAG, "No audio permission — skipping MediaStore scan")
        }

        for (file in querySafFolder(sinceTimestampMs)) {
            byUri.putIfAbsent(file.uri, file)
        }

        val results = byUri.values.toList()
        Log.d(TAG, "Found ${results.size} recording(s) since $sinceTimestampMs")
        return results
    }

    private fun hasAudioPermission(): Boolean {
        val permission = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Manifest.permission.READ_MEDIA_AUDIO
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }
        return ContextCompat.checkSelfPermission(context, permission) ==
            PackageManager.PERMISSION_GRANTED
    }

    /**
     * Scan MediaStore for audio files that look like call recordings based on
     * RELATIVE_PATH / DISPLAY_NAME heuristics covering common OEM folders.
     */
    @RequiresApi(Build.VERSION_CODES.Q)
    private fun queryMediaStore(sinceTimestampMs: Long): List<RecordingFile> {
        val collection = MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL)
        val projection = arrayOf(
            MediaStore.Audio.Media._ID,
            MediaStore.Audio.Media.DISPLAY_NAME,
            MediaStore.Audio.Media.DURATION,
            MediaStore.Audio.Media.SIZE,
            MediaStore.Audio.Media.DATE_MODIFIED,
            MediaStore.Audio.Media.DATE_ADDED,
            MediaStore.Audio.Media.RELATIVE_PATH,
        )

        // DATE_MODIFIED / DATE_ADDED are seconds.
        val sinceSec = (sinceTimestampMs / 1000L).coerceAtLeast(0L)
        val selection =
            "(${MediaStore.Audio.Media.DATE_MODIFIED} > ? OR ${MediaStore.Audio.Media.DATE_ADDED} > ?)"
        val selectionArgs = arrayOf(sinceSec.toString(), sinceSec.toString())

        val results = mutableListOf<RecordingFile>()
        val cursor: Cursor? = try {
            context.contentResolver.query(
                collection,
                projection,
                selection,
                selectionArgs,
                "${MediaStore.Audio.Media.DATE_MODIFIED} DESC",
            )
        } catch (e: SecurityException) {
            Log.w(TAG, "MediaStore query denied: ${e.message}")
            return emptyList()
        } catch (e: Exception) {
            Log.e(TAG, "MediaStore query failed: ${e.message}")
            return emptyList()
        }

        cursor?.use {
            val idCol = it.getColumnIndexOrThrow(MediaStore.Audio.Media._ID)
            val nameCol = it.getColumnIndexOrThrow(MediaStore.Audio.Media.DISPLAY_NAME)
            val durCol = it.getColumnIndexOrThrow(MediaStore.Audio.Media.DURATION)
            val sizeCol = it.getColumnIndexOrThrow(MediaStore.Audio.Media.SIZE)
            val modCol = it.getColumnIndexOrThrow(MediaStore.Audio.Media.DATE_MODIFIED)
            val addCol = it.getColumnIndexOrThrow(MediaStore.Audio.Media.DATE_ADDED)
            val pathCol = it.getColumnIndexOrThrow(MediaStore.Audio.Media.RELATIVE_PATH)

            while (it.moveToNext()) {
                val displayName = it.getString(nameCol) ?: continue
                val relativePath = it.getString(pathCol)
                if (!isLikelyCallRecording(relativePath, displayName)) continue

                val modifiedSec = it.getLong(modCol)
                val addedSec = it.getLong(addCol)
                val lastModifiedMs = maxOf(modifiedSec, addedSec) * 1000L
                if (lastModifiedMs <= sinceTimestampMs) continue

                val id = it.getLong(idCol)
                val contentUri = Uri.withAppendedPath(collection, id.toString())
                var durationMs = it.getLong(durCol)
                if (durationMs <= 0L) {
                    durationMs = probeDurationMs(contentUri)
                }

                results.add(
                    RecordingFile(
                        uri = contentUri.toString(),
                        displayName = displayName,
                        durationMs = durationMs,
                        sizeBytes = it.getLong(sizeCol),
                        lastModifiedMs = lastModifiedMs,
                    ),
                )
            }
        }
        Log.d(TAG, "MediaStore yielded ${results.size} likely call recording(s)")
        return results
    }

    /**
     * Recursively list audio under the user-selected SAF tree (optional).
     */
    @RequiresApi(Build.VERSION_CODES.Q)
    private fun querySafFolder(sinceTimestampMs: Long): List<RecordingFile> {
        val uriString = prefs.getString(KEY_FOLDER_URI, null)
        if (uriString.isNullOrBlank()) return emptyList()

        val treeUri = Uri.parse(uriString)
        val rootDocId = try {
            DocumentsContract.getTreeDocumentId(treeUri)
        } catch (e: Exception) {
            Log.w(TAG, "Invalid tree URI: $uriString — ${e.message}")
            return emptyList()
        }

        val results = mutableListOf<RecordingFile>()
        try {
            collectSafAudio(treeUri, rootDocId, sinceTimestampMs, results, depth = 0)
        } catch (e: SecurityException) {
            Log.w(TAG, "URI permission revoked for $uriString: ${e.message}")
            prefs.edit().remove(KEY_FOLDER_URI).apply()
            return emptyList()
        } catch (e: Exception) {
            Log.e(TAG, "SAF query failed for $uriString: ${e.message}")
            return emptyList()
        }
        Log.d(TAG, "SAF folder yielded ${results.size} recording(s)")
        return results
    }

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun collectSafAudio(
        treeUri: Uri,
        parentDocId: String,
        sinceTimestampMs: Long,
        out: MutableList<RecordingFile>,
        depth: Int,
    ) {
        // Bound recursion — OEM trees are shallow (Recordings → Call → files).
        if (depth > 6) return

        val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, parentDocId)
        val projection = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE,
            DocumentsContract.Document.COLUMN_SIZE,
            DocumentsContract.Document.COLUMN_LAST_MODIFIED,
        )

        val cursor = context.contentResolver.query(childrenUri, projection, null, null, null)
            ?: return

        cursor.use {
            val idCol = it.getColumnIndexOrThrow(DocumentsContract.Document.COLUMN_DOCUMENT_ID)
            val nameCol = it.getColumnIndexOrThrow(DocumentsContract.Document.COLUMN_DISPLAY_NAME)
            val mimeCol = it.getColumnIndexOrThrow(DocumentsContract.Document.COLUMN_MIME_TYPE)
            val sizeCol = it.getColumnIndexOrThrow(DocumentsContract.Document.COLUMN_SIZE)
            val modCol = it.getColumnIndexOrThrow(DocumentsContract.Document.COLUMN_LAST_MODIFIED)

            while (it.moveToNext()) {
                val mimeType = it.getString(mimeCol) ?: continue
                val docId = it.getString(idCol) ?: continue
                val displayName = it.getString(nameCol) ?: docId

                if (mimeType == DocumentsContract.Document.MIME_TYPE_DIR) {
                    collectSafAudio(treeUri, docId, sinceTimestampMs, out, depth + 1)
                    continue
                }

                if (!mimeType.startsWith("audio/") && !isAudioExtension(displayName)) continue

                val lastModified = it.getLong(modCol)
                if (lastModified <= sinceTimestampMs) continue

                val fileUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, docId)
                var durationMs = probeDurationMs(fileUri)

                out.add(
                    RecordingFile(
                        uri = fileUri.toString(),
                        displayName = displayName,
                        durationMs = durationMs,
                        sizeBytes = it.getLong(sizeCol),
                        lastModifiedMs = lastModified,
                    ),
                )
            }
        }
    }

    private fun probeDurationMs(uri: Uri): Long {
        if (durationProbesRemaining <= 0) return 0L
        durationProbesRemaining--
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(context, uri)
            val raw = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
            raw?.toLongOrNull() ?: 0L
        } catch (e: Exception) {
            Log.d(TAG, "Duration probe failed for $uri: ${e.message}")
            0L
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {
            }
        }
    }

    companion object {
        /**
         * Path / name heuristics for OEM call-recorder folders across Samsung,
         * Xiaomi/MIUI, Tecno/HiOS, Infinix/XOS, Pixel, and generic Android.
         */
        private val PATH_HINTS = listOf(
            "recordings/call",
            "recordings/calls",
            "call recordings",
            "call_recordings",
            "callrecordings",
            "call_recorder",
            "callrecorder",
            "call_record",
            "callrecord",
            "phonerecord",
            "phone_record",
            "phone record",
            "sound_recorder/call",
            "miui/sound_recorder",
            "recorder/call",
            "record/call",
            "call recording",
            "voicecall",
            "voice_call",
            "voice call",
            "call/rec",
            "recordings/phone",
            "sounds/call",
        )

        fun isLikelyCallRecording(relativePath: String?, displayName: String): Boolean {
            val path = (relativePath ?: "").lowercase().replace('\\', '/')
            val name = displayName.lowercase()

            if (PATH_HINTS.any { path.contains(it) }) return true

            // Folder mentions call + record/sound/recorder/phone.
            if (path.contains("call") &&
                (path.contains("record") || path.contains("sound") ||
                    path.contains("recorder") || path.contains("phone"))
            ) {
                return true
            }

            // Filename patterns used by many dialers.
            if (name.startsWith("call_") ||
                name.startsWith("call-") ||
                name.startsWith("call recording") ||
                (name.contains("call") && name.contains("record"))
            ) {
                return true
            }

            return false
        }

        private fun isAudioExtension(name: String): Boolean {
            val lower = name.lowercase()
            return lower.endsWith(".m4a") ||
                lower.endsWith(".amr") ||
                lower.endsWith(".mp3") ||
                lower.endsWith(".aac") ||
                lower.endsWith(".wav") ||
                lower.endsWith(".ogg") ||
                lower.endsWith(".3gp") ||
                lower.endsWith(".flac")
        }
    }
}
