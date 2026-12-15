import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/crypto/db_key_manager.dart';
import '../core/db/call_events_repository.dart';
import '../core/db/call_plan_repository.dart';
import '../core/db/database.dart';
import '../core/db/leads_repository.dart';
import '../core/db/pending_drain_service.dart';
import '../core/db/reminders_repository.dart';
import '../core/pigeon/call_log_api.g.dart';
import '../core/settings/app_settings.dart';
export '../features/settings/permission_status_controller.dart'
    show
        BridgeHealth,
        PermissionStatusController,
        bridgeHealthProvider,
        permissionStatusProvider;
import '../core/utils/image_service.dart';
import '../core/utils/lookup_index_service.dart';
import '../features/calls/lead_recording_archive_service.dart';
import '../features/calls/recording_scan_service.dart';
import '../features/cloud/cloud_auth_service.dart';
import '../features/cloud/cloud_backup_service.dart';
import '../features/cloud/cloud_device_service.dart';
import '../features/cloud/delete_account_service.dart';
import '../features/cloud/e2e_key_service.dart';
import '../features/importexport/import_export_repository.dart';
import '../features/reminders/alarm_service.dart';
import '../features/reminders/call_plan_service.dart';
import '../features/reminders/reminder_service.dart';
import '../features/reminders/schedule_models.dart';
export '../features/reminders/schedule_models.dart'
    show
        CallPlanState,
        LeadCallOutcome,
        ScheduleCloseReason,
        ScheduleProgress;
import '../features/search/lead_filter.dart';
import '../features/security/pin_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Core providers — initialised in bootstrap() before ProviderScope mounts
// ─────────────────────────────────────────────────────────────────────────────

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  throw UnimplementedError('appDatabaseProvider must be overridden.');
});

final appSettingsProvider = Provider<AppSettings>((ref) {
  throw UnimplementedError('appSettingsProvider must be overridden.');
});

// ─────────────────────────────────────────────────────────────────────────────
// Service providers
// ─────────────────────────────────────────────────────────────────────────────

final imageServiceProvider = Provider<ImageService>((_) => const ImageService());

final lookupIndexServiceProvider =
    Provider<LookupIndexService>((_) => const LookupIndexService());

// ─────────────────────────────────────────────────────────────────────────────
// Repository providers
// ─────────────────────────────────────────────────────────────────────────────

final leadsRepositoryProvider = Provider<LeadsRepository>((ref) {
  return LeadsRepository(ref.watch(appDatabaseProvider));
});

final callEventsRepositoryProvider = Provider<CallEventsRepository>((ref) {
  return CallEventsRepository(ref.watch(appDatabaseProvider));
});

final remindersRepositoryProvider = Provider<RemindersRepository>((ref) {
  return RemindersRepository(ref.watch(appDatabaseProvider));
});

final callPlanRepositoryProvider = Provider<CallPlanRepository>((ref) {
  return CallPlanRepository(ref.watch(appDatabaseProvider));
});

final leadRecordingArchiveServiceProvider =
    Provider<LeadRecordingArchiveService>((ref) {
  return LeadRecordingArchiveService(
    callEventsRepo: ref.watch(callEventsRepositoryProvider),
  );
});

final recordingScanServiceProvider = Provider<RecordingScanService>((ref) {
  return RecordingScanService(
    callEventsRepo: ref.watch(callEventsRepositoryProvider),
    archiveService: ref.watch(leadRecordingArchiveServiceProvider),
  );
});

final pendingDrainServiceProvider = Provider<PendingDrainService>((ref) {
  return PendingDrainService(
    callEventsRepository: ref.watch(callEventsRepositoryProvider),
    leadsRepository: ref.watch(leadsRepositoryProvider),
    lookupIndexService: ref.watch(lookupIndexServiceProvider),
    db: ref.watch(appDatabaseProvider),
    recordingScanService: ref.watch(recordingScanServiceProvider),
  );
});

// ─────────────────────────────────────────────────────────────────────────────
// Leads UI providers
// ─────────────────────────────────────────────────────────────────────────────

/// Stream of all non-archived leads, newest first.
final watchLeadsProvider = StreamProvider<List<Lead>>((ref) {
  return ref.watch(leadsRepositoryProvider).watchAllLeads();
});

/// Single lead by id.
final leadDetailProvider =
    FutureProvider.family<Lead?, String>((ref, id) async {
  return ref.watch(leadsRepositoryProvider).getLeadById(id);
});

/// Phones for a lead.
final leadPhonesProvider =
    FutureProvider.family<List<LeadPhone>, String>((ref, leadId) async {
  return ref.watch(leadsRepositoryProvider).getPhonesForLead(leadId);
});

/// Sections for a lead.
final leadSectionsProvider =
    FutureProvider.family<List<LeadSection>, String>((ref, leadId) async {
  return ref.watch(leadsRepositoryProvider).getSectionsForLead(leadId);
});

/// Images for a lead.
final leadImagesProvider =
    FutureProvider.family<List<LeadImage>, String>((ref, leadId) async {
  return ref.watch(leadsRepositoryProvider).getImagesForLead(leadId);
});

/// Batched list extras (primary phone + extra-phone count + first image path)
/// for every lead id in the joined [idsKey] (`id1\u0001id2…`).
///
/// Keyed by a stable string so rebuilds with the same visible set do not
/// refetch (List identity would otherwise bust the family cache every frame).
///
/// Usage: `ref.watch(leadListExtrasProvider(ids.join('\u0001')))`
final leadListExtrasProvider =
    FutureProvider.family<Map<String, LeadListExtras>, String>(
  (ref, idsKey) async {
    final leadIds =
        idsKey.isEmpty ? const <String>[] : idsKey.split('\u0001');
    return ref.watch(leadsRepositoryProvider).getLeadListExtras(leadIds);
  },
);

/// Filtered lead query for the home list (stable [LeadFilter] equality).
final filteredLeadsProvider =
    FutureProvider.family<List<Lead>, LeadFilter>((ref, filter) async {
  return ref.watch(leadsRepositoryProvider).queryLeads(filter);
});

/// Recordings attached to a call event — cached so list/detail rows do not
/// spawn a new Future on every rebuild.
final callRecordingsProvider =
    FutureProvider.family<List<CallRecording>, int>((ref, callEventId) async {
  return ref
      .watch(callEventsRepositoryProvider)
      .getRecordingsForCall(callEventId);
});

/// Call history stream for a lead.
final leadCallsProvider =
    StreamProvider.family<List<CallEvent>, String>((ref, leadId) {
  return ref.watch(callEventsRepositoryProvider).watchCallsForLead(leadId);
});

/// Emits the most-recent call events any time the call_events table changes.
/// RecentCallsScreen subscribes to this so it re-enriches automatically after
/// a drain (e.g. on app resume) without a manual refresh.
final watchRecentCallEventsProvider = StreamProvider<List<CallEvent>>((ref) {
  return ref
      .watch(callEventsRepositoryProvider)
      .watchRecentCallEvents(limit: 200);
});

/// Device call-log rows for a lead's phones (newest first, up to 100).
///
/// Used by lead detail so registered leads show full phone history, not only
/// screening-persisted [CallEvent]s.
final leadDeviceCallLogProvider =
    FutureProvider.family<List<CallLogEntry>, String>((ref, leadId) async {
  final phones =
      await ref.watch(leadsRepositoryProvider).getPhonesForLead(leadId);
  if (phones.isEmpty) return const [];

  final e164s = phones.map((p) => p.e164).toSet();
  try {
    final raw = await CallLogApiClient().getRecentCalls(0, 100);
    return raw
        .whereType<CallLogEntry>()
        .where((e) => e164s.contains(e.e164))
        .toList();
  } catch (_) {
    return const [];
  }
});

/// Distinct non-null business types (trimmed, case-insensitive deduped).
final businessTypesProvider = FutureProvider<List<String>>((ref) async {
  return ref.watch(leadsRepositoryProvider).getDistinctBusinessTypes();
});

// ─────────────────────────────────────────────────────────────────────────────
// Phase 4 — Merge providers
// ─────────────────────────────────────────────────────────────────────────────

/// Find duplicate leads whose e164 phones conflict with [e164s].
/// Pass [excludeLeadId] when editing an existing lead to skip its own phones.
///
/// Example:
///   ref.read(duplicatesByPhonesProvider(
///     (e164s: ['+251911...'], excludeLeadId: null)
///   ).future)
final duplicatesByPhonesProvider = FutureProvider.family<List<Lead>,
    ({List<String> e164s, String? excludeLeadId})>(
  (ref, args) async {
    return ref.watch(leadsRepositoryProvider).findDuplicatesByPhones(
          args.e164s,
          excludeLeadId: args.excludeLeadId,
        );
  },
);

// ─────────────────────────────────────────────────────────────────────────────
// Phase 6 — Reminders and Call Plan providers
// ─────────────────────────────────────────────────────────────────────────────

final alarmServiceProvider = Provider<AlarmService>((_) => AlarmService());

final reminderServiceProvider = Provider<ReminderService>((ref) {
  return ReminderService(
    remindersRepo: ref.watch(remindersRepositoryProvider),
    alarmService: ref.watch(alarmServiceProvider),
    leadsRepo: ref.watch(leadsRepositoryProvider),
  );
});

/// Pending reminder for a single lead (null when none) — live stream.
final leadReminderProvider =
    StreamProvider.family<Reminder?, String>((ref, leadId) {
  return ref
      .watch(remindersRepositoryProvider)
      .watchPendingReminderForLead(leadId);
});

/// Stream of all PENDING reminders — used by boot-drain + reminder badge.
final pendingRemindersProvider = StreamProvider<List<Reminder>>((ref) {
  return ref.watch(remindersRepositoryProvider).watchPendingReminders();
});

final callPlanServiceProvider = Provider<CallPlanService>((ref) {
  return CallPlanService(
    callPlanRepo: ref.watch(callPlanRepositoryProvider),
    alarmService: ref.watch(alarmServiceProvider),
    leadsRepo: ref.watch(leadsRepositoryProvider),
  );
});

/// Open (PENDING + ACTIVE) call-plan schedules — live stream, no refresh needed.
final pendingCallPlanSchedulesProvider =
    StreamProvider<List<CallPlanSchedule>>((ref) {
  return ref.watch(callPlanRepositoryProvider).watchOpenSchedules();
});

/// Lead IDs still PENDING in any open call plan (rebuilds when open plans change).
final openPlanLeadIdsProvider = FutureProvider<Set<String>>((ref) async {
  // Depend on the open-schedule stream so the set refreshes live.
  await ref.watch(pendingCallPlanSchedulesProvider.future);
  return ref.watch(callPlanRepositoryProvider).getLeadIdsInOpenPlans();
});

/// Business-type filters already set on open call plans.
final openPlanBusinessTypeFiltersProvider =
    FutureProvider<Set<String>>((ref) async {
  await ref.watch(pendingCallPlanSchedulesProvider.future);
  return ref
      .watch(callPlanRepositoryProvider)
      .getOpenPlanBusinessTypeFilters();
});

/// A single CallPlanSchedule by id (live).
final callPlanScheduleProvider =
    StreamProvider.family<CallPlanSchedule?, String>((ref, id) {
  return ref.watch(callPlanRepositoryProvider).watchScheduleById(id);
});

/// Live progress for a schedule (called / remaining / total).
final callPlanProgressProvider =
    StreamProvider.family<ScheduleProgress, String>((ref, scheduleId) {
  return ref.watch(callPlanRepositoryProvider).watchProgress(scheduleId);
});

/// Live CallPlanLead rows for a schedule.
final callPlanLeadRowsProvider =
    StreamProvider.family<List<CallPlanLead>, String>((ref, scheduleId) {
  return ref.watch(callPlanRepositoryProvider).watchLeadsForSchedule(scheduleId);
});

/// Schedules whose trigger falls in [[fromMs], [toMs]] (month/year history).
final callPlanSchedulesInRangeProvider = StreamProvider.family<
    List<CallPlanSchedule>,
    ({int fromMs, int toMs})>((ref, range) {
  return ref.watch(callPlanRepositoryProvider).watchSchedulesInRange(
        fromMs: range.fromMs,
        toMs: range.toMs,
      );
});

/// History events in a date range (for calendar day drill-down).
final callPlanHistoryInRangeProvider = StreamProvider.family<
    List<CallPlanHistoryData>,
    ({int fromMs, int toMs})>((ref, range) {
  return ref.watch(callPlanRepositoryProvider).watchHistoryInRange(
        fromMs: range.fromMs,
        toMs: range.toMs,
      );
});

/// Prioritised lead list for a given CallPlanSchedule.
///
/// Priority order:
///   1. Chosen leads  (CallPlanLeads rows still PENDING)
///   2. Business-type filter  (if schedule.filterBusinessType != null)
///   3. Due-today  (leads with a PENDING reminder due today)
///
/// Deduplication is applied so a lead appears at most once.
/// Rebuilds when lead rows change so outcomes update the queue live.
final callPlanLeadsProvider =
    FutureProvider.family<List<Lead>, CallPlanSchedule>((ref, schedule) async {
  final leadsRepo = ref.watch(leadsRepositoryProvider);
  final remRepo = ref.watch(remindersRepositoryProvider);

  // Depend on the live lead-row stream so marking outcomes refreshes the queue.
  final chosenRows =
      await ref.watch(callPlanLeadRowsProvider(schedule.id).future);

  final seen = <String>{};
  final result = <Lead>[];

  // 1. Chosen leads still in the live queue (pending or no-answer retry).
  for (final row in chosenRows) {
    if (!LeadCallOutcome.staysInQueue(row.outcome)) continue;
    final lead = await leadsRepo.getLeadById(row.leadId);
    if (lead != null && !lead.archived && seen.add(lead.id)) {
      result.add(lead);
    }
  }

  // If the schedule already has pinned leads, don't expand to filter/due-today
  // — progress tracking is pinned-row based.
  if (chosenRows.isNotEmpty) return result;

  // 2. Business-type filter.
  if (schedule.filterBusinessType != null) {
    final all = await leadsRepo.watchAllLeads().first;
    for (final lead in all) {
      if (lead.businessType == schedule.filterBusinessType &&
          seen.add(lead.id)) {
        result.add(lead);
      }
    }
  }

  // 3. Due-today leads (have a PENDING reminder due today).
  final pending = await remRepo.getPendingReminders();
  final todayStart = DateTime.now()
      .copyWith(hour: 0, minute: 0, second: 0, millisecond: 0)
      .millisecondsSinceEpoch;
  final todayEnd = DateTime.now()
      .copyWith(hour: 23, minute: 59, second: 59, millisecond: 999)
      .millisecondsSinceEpoch;

  for (final reminder in pending) {
    if (reminder.dueAt < todayStart || reminder.dueAt > todayEnd) continue;
    final lead = await leadsRepo.getLeadById(reminder.leadId);
    if (lead != null && !lead.archived && seen.add(lead.id)) {
      result.add(lead);
    }
  }

  return result;
});

// ─────────────────────────────────────────────────────────────────────────────
// Phase 7 — Search + Import/Export providers
// ─────────────────────────────────────────────────────────────────────────────

/// Import/Export repository (CSV, XLSX export + import with conflict resolution).
final importExportRepositoryProvider =
    Provider<ImportExportRepository>((ref) {
  return ImportExportRepository(
    leadsRepo: ref.watch(leadsRepositoryProvider),
    callEventsRepo: ref.watch(callEventsRepositoryProvider),
    remindersRepo: ref.watch(remindersRepositoryProvider),
    lookupIndex: ref.watch(lookupIndexServiceProvider),
  );
});

/// Active filter used by SearchScreen. Reset to empty when leaving search.
final searchFilterProvider =
    StateProvider<LeadFilter>((ref) => LeadFilter.empty);

// ─────────────────────────────────────────────────────────────────────────────
// Lead-picker status — active plan + pending reminder flags for all leads
// ─────────────────────────────────────────────────────────────────────────────

/// A lightweight status record attached to each lead in the picker.
class LeadPickerStatus {
  const LeadPickerStatus({
    required this.hasActivePlan,
    required this.hasPendingReminder,
  });

  /// Lead is pinned in at least one open (PENDING/ACTIVE) call plan.
  final bool hasActivePlan;

  /// Lead has at least one PENDING reminder.
  final bool hasPendingReminder;

  bool get hasAny => hasActivePlan || hasPendingReminder;
}

/// Returns a [Map<leadId, LeadPickerStatus>] derived from open call plans and
/// pending reminders so the lead picker can warn about duplicates.
///
/// Rebuilds whenever open plans or pending reminders change.
final leadPickerStatusProvider =
    FutureProvider<Map<String, LeadPickerStatus>>((ref) async {
  // Track both streams so we rebuild when either changes.
  final planLeadIds = await ref.watch(openPlanLeadIdsProvider.future);
  final reminders = await ref.watch(pendingRemindersProvider.future);

  final reminderLeadIds = reminders.map((r) => r.leadId).toSet();

  final allLeadIds = {...planLeadIds, ...reminderLeadIds};
  final result = <String, LeadPickerStatus>{};
  for (final id in allLeadIds) {
    result[id] = LeadPickerStatus(
      hasActivePlan: planLeadIds.contains(id),
      hasPendingReminder: reminderLeadIds.contains(id),
    );
  }
  return result;
});

// ─────────────────────────────────────────────────────────────────────────────
// Phase 8 — Security & Localisation providers
// ─────────────────────────────────────────────────────────────────────────────

/// PIN service singleton — holds in-memory lockout state.
final pinServiceProvider = Provider<PinService>((ref) {
  return PinService(ref.watch(appSettingsProvider));
});

/// Currently active locale code ("en" or "am").
/// Watching this triggers a rebuild of [KikoApp], switching the locale.
final localePrefProvider = StateProvider<String>((ref) {
  return ref.watch(appSettingsProvider).language;
});

/// Persisted appearance preference (`system` / `light` / `dark`).
final themeModePrefProvider = StateProvider<String>((ref) {
  return ref.watch(appSettingsProvider).themeMode;
});

// ─────────────────────────────────────────────────────────────────────────────
// Phase 9 — Cloud providers
// ─────────────────────────────────────────────────────────────────────────────

final cloudAuthServiceProvider = Provider<CloudAuthService>((ref) {
  return CloudAuthService();
});

final e2eKeyServiceProvider = Provider<E2EKeyService>((ref) {
  return E2EKeyService(ref.watch(appSettingsProvider));
});

final cloudDeviceServiceProvider = Provider<CloudDeviceService>((ref) {
  return CloudDeviceService(ref.watch(appSettingsProvider));
});

final cloudBackupServiceProvider = Provider<CloudBackupService>((ref) {
  return CloudBackupService(
    db: ref.watch(appDatabaseProvider),
    settings: ref.watch(appSettingsProvider),
    keyService: ref.watch(e2eKeyServiceProvider),
  );
});

final deleteAccountServiceProvider = Provider<DeleteAccountService>((ref) {
  return DeleteAccountService(
    settings: ref.watch(appSettingsProvider),
    db: ref.watch(appDatabaseProvider),
  );
});

/// Stream of Firebase Auth state changes.
final authStateProvider = StreamProvider<User?>((ref) {
  return ref.watch(cloudAuthServiceProvider).authStateChanges;
});

/// True once onboarding is complete.
final onboardingCompleteProvider = Provider<bool>((ref) {
  return ref.watch(appSettingsProvider).onboardingComplete;
});

// ─────────────────────────────────────────────────────────────────────────────
// Bootstrap result
// ─────────────────────────────────────────────────────────────────────────────

// BridgeHealth + bridgeHealthProvider + permissionStatusProvider live in
// features/settings/permission_status_controller.dart (re-exported above).

class BootstrapResult {
  const BootstrapResult({
    required this.db,
    required this.settings,
    required this.requiresLock,
  });
  final AppDatabase db;
  final AppSettings settings;

  /// True when a PIN is set — cold start must open on the lock screen.
  final bool requiresLock;
}

/// Opens DB + resolves lock state. Pass [settings] when prefs were already
/// loaded (e.g. to paint a themed splash before heavy init).
Future<BootstrapResult> bootstrap({AppSettings? settings}) async {
  final resolved = settings ??
      AppSettings(prefs: await SharedPreferences.getInstance());
  final keyManager = DbKeyManager();
  final hexKey = await keyManager.getOrCreateKey();

  Future<AppDatabase> openVerified() async {
    final db = AppDatabase(openEncryptedDatabase(hexKey));
    await db.verifyFts5Available();
    return db;
  }

  // PIN check is independent of DB — run in parallel for a faster gate.
  final lockFuture = resolved.hasPinSet();
  final deviceFuture = resolved.getOrCreateDeviceId();

  AppDatabase db;
  try {
    db = await openVerified();
  } on DatabaseDecryptException catch (e) {
    // Keystore key rotated / DB orphaned after wipe → recreate empty DB so
    // launch is not stuck on the splash forever.
    if (kDebugMode) {
      debugPrint(
        '[Kiko] bootstrap: DB decrypt failed ($e) — recreating empty DB',
      );
    }
    await deleteKikoDatabaseFiles();
    db = await openVerified();
  }

  final results = await Future.wait<Object>([lockFuture, deviceFuture]);
  final requiresLock = results[0] as bool;

  return BootstrapResult(
    db: db,
    settings: resolved,
    requiresLock: requiresLock,
  );
}
