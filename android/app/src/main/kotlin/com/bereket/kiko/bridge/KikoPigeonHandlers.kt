package com.bereket.kiko.bridge

import com.bereket.kiko.pigeon.LookupEntry
import com.bereket.kiko.pigeon.LookupIndexApi
import com.bereket.kiko.pigeon.OverlaySettings
import com.bereket.kiko.pigeon.PendingCallEvent
import com.bereket.kiko.pigeon.PendingEventsApi
import com.bereket.kiko.pigeon.SettingsSyncApi

// ─────────────────────────────────────────────────────────────────────────────
// KikoPigeonHandlers
// ─────────────────────────────────────────────────────────────────────────────
//
// Implements the Pigeon HostApi contracts:
//  • LookupIndexApiImpl     — delegates to EncryptedLookupStore
//  • PendingEventsApiImpl   — delegates to PendingEventQueue
//  • SettingsSyncApiImpl    — delegates to PendingEventQueue (overlay mirror)
//
// PermissionsApiImpl lives in PermissionsApiImpl.kt (Activity Result APIs).
// ─────────────────────────────────────────────────────────────────────────────

// ── LookupIndex ──────────────────────────────────────────────────────────────

class LookupIndexApiImpl(
    private val store: EncryptedLookupStore,
) : LookupIndexApi {

    override fun upsertEntry(entry: LookupEntry) {
        store.upsertEntry(
            com.bereket.kiko.bridge.LookupEntry(
                e164       = entry.e164,
                name       = entry.name,
                statusCode = entry.statusCode,
                lastNote   = entry.lastNote,
                lastCallAt = entry.lastCallAt,
            )
        )
    }

    override fun removeEntry(e164: String) {
        store.removeEntry(e164)
    }

    override fun rebuildIndex(entries: List<LookupEntry?>) {
        val bridgeEntries = entries.filterNotNull().map { e ->
            com.bereket.kiko.bridge.LookupEntry(
                e164       = e.e164,
                name       = e.name,
                statusCode = e.statusCode,
                lastNote   = e.lastNote,
                lastCallAt = e.lastCallAt,
            )
        }
        store.rebuildIndex(bridgeEntries)
    }

    override fun lookupByE164(e164: String, callback: (Result<LookupEntry?>) -> Unit) {
        val stored = store.lookup(e164)
        if (stored == null) {
            callback(Result.success(null))
            return
        }
        callback(
            Result.success(
                LookupEntry(
                    e164       = stored.e164,
                    name       = stored.name,
                    statusCode = stored.statusCode,
                    lastNote   = stored.lastNote,
                    lastCallAt = stored.lastCallAt,
                )
            )
        )
    }
}

// ── PendingEvents ─────────────────────────────────────────────────────────────

class PendingEventsApiImpl(
    private val queue: PendingEventQueue,
) : PendingEventsApi {

    override fun drainPendingEvents(callback: (Result<List<PendingCallEvent?>>) -> Unit) {
        val events = queue.peek().map { e ->
            PendingCallEvent(
                e164        = e.e164,
                callType    = e.callType,
                startedAtMs = e.startedAtMs,
                durationSec = e.durationSec.toLong(),
                statusCode  = e.statusCode,
                isUnknown   = e.isUnknown,
            )
        }
        callback(Result.success(events))
    }

    override fun clearPendingEvents() {
        queue.clear()
    }
}

// ── SettingsSync ─────────────────────────────────────────────────────────────

class SettingsSyncApiImpl(
    private val queue: PendingEventQueue,
) : SettingsSyncApi {

    override fun syncOverlaySettings(settings: OverlaySettings) {
        queue.updateOverlaySettings(
            OverlaySettingsMirror(
                masterEnabled = settings.masterEnabled,
                showHistory   = settings.showHistory,
                askUnknown    = settings.askUnknown,
            )
        )
    }

    override fun getOverlaySettings(callback: (Result<OverlaySettings>) -> Unit) {
        val mirror = queue.getOverlaySettings()
        callback(
            Result.success(
                OverlaySettings(
                    masterEnabled = mirror.masterEnabled,
                    showHistory   = mirror.showHistory,
                    askUnknown    = mirror.askUnknown,
                )
            )
        )
    }
}

