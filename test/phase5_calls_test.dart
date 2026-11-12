import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kiko/app/providers.dart';
import 'package:kiko/core/db/database.dart';
import 'package:kiko/core/db/leads_repository.dart';
import 'package:kiko/core/pigeon/api_shims.dart';
import 'package:kiko/core/settings/app_settings.dart';
import 'package:kiko/core/theme/app_theme.dart';
import 'package:kiko/core/widgets/app_card.dart';
import 'package:kiko/core/widgets/app_empty_state.dart';
import 'package:kiko/features/calls/recent_calls_screen.dart';
import 'package:kiko/features/calls/recording_player_widget.dart';
import 'package:kiko/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeCallLogApi implements CallLogApiShim {
  _FakeCallLogApi(this.entries);
  final List<CallLogEntryShim> entries;

  @override
  Future<List<CallLogEntryShim>> getRecentCalls({
    required int sinceMs,
    required int limit,
  }) async =>
      entries;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late LeadsRepository leadsRepo;
  late AppSettings settings;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    settings = AppSettings(prefs: prefs);
    db = AppDatabase(openInMemoryDatabase());
    leadsRepo = LeadsRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  Widget buildTestApp({required Widget child}) {
    return ProviderScope(
      overrides: [
        leadsRepositoryProvider.overrideWithValue(leadsRepo),
        appSettingsProvider.overrideWithValue(settings),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    );
  }

  group('Phase 5 — Recent Calls & Recording Player Tests', () {
    testWidgets('RecentCallsScreen shows AppEmptyState when call log is empty',
        (tester) async {
      CallLogApiShim.instance = _FakeCallLogApi([]);

      await tester.pumpWidget(buildTestApp(child: const RecentCallsScreen()));
      await tester.pumpAndSettle();

      expect(find.byType(AppEmptyState), findsOneWidget);
      expect(find.text('No recent calls'), findsOneWidget);
      expect(find.text('Refresh'), findsOneWidget);
    });

    testWidgets('RecentCallsScreen renders calls using AppCard',
        (tester) async {
      CallLogApiShim.instance = _FakeCallLogApi([
        const CallLogEntryShim(
          e164: '+251911223344',
          callType: 'INCOMING',
          startedAtMs: 1700000000000,
          durationSec: 45,
          displayName: 'Abebe Kebede',
        ),
      ]);

      await tester.pumpWidget(buildTestApp(child: const RecentCallsScreen()));
      await tester.pumpAndSettle();

      expect(find.byType(AppCard), findsOneWidget);
      expect(find.text('Abebe Kebede'), findsOneWidget);
      expect(find.byIcon(Icons.person_add_rounded), findsOneWidget);
    });

    testWidgets('RecordingPlayerWidget renders active playback card',
        (tester) async {
      await tester.pumpWidget(
        buildTestApp(
          child: const Scaffold(
            body: RecordingPlayerWidget(
              uri: 'file:///path/to/recording.m4a',
              displayName: 'recording_123.m4a',
              durationMs: 75000,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AppCard), findsOneWidget);
      expect(find.text('recording_123.m4a'), findsOneWidget);
      expect(find.text('01:15'), findsOneWidget);
      expect(find.text('External player'), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
    });

    testWidgets('RecordingPlayerWidget renders missing file state',
        (tester) async {
      bool reattachTapped = false;
      bool removeTapped = false;

      await tester.pumpWidget(
        buildTestApp(
          child: Scaffold(
            body: RecordingPlayerWidget(
              uri: 'file:///path/to/deleted.m4a',
              displayName: 'deleted.m4a',
              durationMs: 0,
              isMissing: true,
              onReattach: () => reattachTapped = true,
              onRemove: () => removeTapped = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AppCard), findsOneWidget);
      expect(find.text('deleted.m4a'), findsOneWidget);
      expect(find.text('File not found'), findsOneWidget);
      expect(find.text('Re-attach'), findsOneWidget);
      expect(find.text('Remove'), findsOneWidget);

      await tester.tap(find.text('Re-attach'));
      expect(reattachTapped, isTrue);

      await tester.tap(find.text('Remove'));
      expect(removeTapped, isTrue);
    });
  });
}
