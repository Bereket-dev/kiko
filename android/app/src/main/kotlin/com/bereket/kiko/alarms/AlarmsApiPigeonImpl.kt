package com.bereket.kiko.alarms

import com.bereket.kiko.pigeon.AlarmsApi
import com.bereket.kiko.pigeon.ScheduledAlarm

// ─────────────────────────────────────────────────────────────────────────────
// AlarmsApiPigeonImpl
// ─────────────────────────────────────────────────────────────────────────────
//
// Bridges the Pigeon-generated [AlarmsApi] interface to [AlarmsApiImpl].
//
// Registered in KikoApplication.registerActivityHandlers:
//   AlarmsApi.setUp(messenger, AlarmsApiPigeonImpl(alarmsApi))
// ─────────────────────────────────────────────────────────────────────────────

class AlarmsApiPigeonImpl(
    private val impl: AlarmsApiImpl,
) : AlarmsApi {

    override fun scheduleAlarm(alarm: ScheduledAlarm) {
        impl.scheduleAlarm(
            alarmId          = alarm.alarmId,
            triggerAtMs      = alarm.triggerAtMs,
            routeUri         = alarm.routeUri,
            title            = alarm.title,
            body             = alarm.body,
            // isCallPlan is inferred from routeUri prefix ("/call-plan/").
            isCallPlan       = alarm.routeUri.startsWith("/call-plan/"),
            phoneNumber      = alarm.phoneNumber,
            snoozeDurationMin = alarm.snoozeDurationMin,
        )
    }

    override fun cancelAlarm(alarmId: String) {
        impl.cancelAlarm(alarmId)
    }

    override fun cancelAllAlarms() {
        impl.cancelAllAlarms()
    }
}
