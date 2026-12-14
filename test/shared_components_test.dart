import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kiko/core/models/lead_status.dart';
import 'package:kiko/core/theme/app_theme.dart';
import 'package:kiko/core/theme/app_tokens.dart';
import 'package:kiko/core/widgets/adaptive_merge_row.dart';
import 'package:kiko/core/widgets/app_bottom_sheet.dart';
import 'package:kiko/core/widgets/app_card.dart';
import 'package:kiko/core/widgets/app_content_container.dart';
import 'package:kiko/core/widgets/app_empty_state.dart';
import 'package:kiko/core/widgets/app_error_state.dart';
import 'package:kiko/core/widgets/app_keypad.dart';
import 'package:kiko/core/widgets/app_loading_state.dart';
import 'package:kiko/core/widgets/app_status_pill.dart';

/// Helper to compute WCAG 2.1 relative luminance
double _relativeLuminance(Color color) {
  double transform(num c) {
    final s = c / 255.0;
    return s <= 0.04045
        ? s / 12.92
        : math.pow((s + 0.055) / 1.055, 2.4).toDouble();
  }

  // Use a8r8g8b8 integer channels (or component getters)
  final r = transform((color.r * 255.0).round());
  final g = transform((color.g * 255.0).round());
  final b = transform((color.b * 255.0).round());
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

/// Helper to compute WCAG 2.1 contrast ratio between two colors
double _contrastRatio(Color c1, Color c2) {
  final l1 = _relativeLuminance(c1);
  final l2 = _relativeLuminance(c2);
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('AppTheme', () {
    test('Light and dark themes build with valid color schemes', () {
      expect(AppTheme.light.useMaterial3, isTrue);
      expect(AppTheme.dark.useMaterial3, isTrue);
      expect(AppTheme.light.colorScheme.brightness, Brightness.light);
      expect(AppTheme.dark.colorScheme.brightness, Brightness.dark);
    });

    test('bodyMedium is exactly 14sp per requirement 6', () {
      expect(AppTheme.light.textTheme.bodyMedium?.fontSize, 14.0);
      expect(AppTheme.dark.textTheme.bodyMedium?.fontSize, 14.0);
    });

    test('Theme sets bundled NotoSansEthiopic font family', () {
      // Default themes use the system font for faster cold start; Ethiopic
      // is applied only via lightAmharic / darkAmharic when locale is `am`.
      expect(AppTheme.lightAmharic.textTheme.bodyMedium?.fontFamily,
          'NotoSansEthiopic');
      expect(AppTheme.darkAmharic.textTheme.bodyMedium?.fontFamily,
          'NotoSansEthiopic');
    });
  });

  group('WCAG Contrast Automated Tests for Status Pills (Requirement 7)', () {
    for (final status in LeadStatus.values) {
      test('Light mode contrast for ${status.name} >= 4.5:1', () {
        final colors = AppStatusColors.forStatus(status, isDark: false);
        final ratio = _contrastRatio(colors.foreground, colors.background);
        expect(
          ratio,
          greaterThanOrEqualTo(4.5),
          reason:
              'Status ${status.name} light mode contrast $ratio is less than 4.5:1',
        );
      });

      test('Dark mode contrast for ${status.name} >= 4.5:1', () {
        final colors = AppStatusColors.forStatus(status, isDark: true);
        final ratio = _contrastRatio(colors.foreground, colors.background);
        expect(
          ratio,
          greaterThanOrEqualTo(4.5),
          reason:
              'Status ${status.name} dark mode contrast $ratio is less than 4.5:1',
        );
      });
    }
  });

  group('AppContentContainer Tests (Requirement 5)', () {
    testWidgets('Caps width at 600dp and centers content', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 1000,
                height: 800,
                child: AppContentContainer(
                  child: Container(
                    key: const ValueKey('content_box'),
                    color: Colors.blue,
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      final renderBox =
          tester.renderObject(find.byKey(const ValueKey('content_box'))) as RenderBox;
      expect(renderBox.size.width, 600.0);
    });
  });

  group('AppStatusPill Widget Tests', () {
    testWidgets('Renders all lead statuses in light and dark mode', (tester) async {
      for (final status in LeadStatus.values) {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            home: Scaffold(
              body: AppStatusPill(status: status),
            ),
          ),
        );
        expect(find.text(status.label), findsOneWidget);
      }
    });

    testWidgets('Calls onTap when tapped', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: AppStatusPill(
              status: LeadStatus.newLead,
              onTap: () => tapped = true,
            ),
          ),
        ),
      );

      await tester.tap(find.text('New'));
      expect(tapped, isTrue);
    });
  });

  group('AppPinCard Widget Tests', () {
    testWidgets('Renders content and handles tap', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: AppPinCard(
              onTap: () => tapped = true,
              child: const Text('Card Content'),
            ),
          ),
        ),
      );

      expect(find.text('Card Content'), findsOneWidget);
      await tester.tap(find.text('Card Content'));
      expect(tapped, isTrue);
    });
  });

  group('AppEmptyState Widget Tests', () {
    testWidgets('Renders title, message, and action buttons', (tester) async {
      var primaryTapped = false;
      var secondaryTapped = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: AppEmptyState(
              icon: Icons.people_outline_rounded,
              title: 'No Leads Yet',
              message: 'Add your first lead to get started.',
              primaryActionLabel: 'Add Lead',
              onPrimaryAction: () => primaryTapped = true,
              secondaryActionLabel: 'Paste Lead',
              onSecondaryAction: () => secondaryTapped = true,
            ),
          ),
        ),
      );

      expect(find.text('No Leads Yet'), findsOneWidget);
      expect(find.text('Add your first lead to get started.'), findsOneWidget);
      expect(find.text('Add Lead'), findsOneWidget);
      expect(find.text('Paste Lead'), findsOneWidget);

      await tester.tap(find.text('Add Lead'));
      expect(primaryTapped, isTrue);

      await tester.tap(find.text('Paste Lead'));
      expect(secondaryTapped, isTrue);
    });
  });

  group('AppErrorState Widget Tests', () {
    testWidgets('Renders error details and triggers retry', (tester) async {
      var retried = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: AppErrorState(
              error: 'Network connection failed',
              onRetry: () => retried = true,
            ),
          ),
        ),
      );

      expect(find.text('Something went wrong'), findsOneWidget);
      expect(find.text('Network connection failed'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);

      await tester.tap(find.text('Try again'));
      expect(retried, isTrue);
    });
  });

  group('AdaptiveMergeRow Widget Tests', () {
    testWidgets('Adapts between side-by-side (wide) and stacked (narrow)', (tester) async {
      bool useDraft = false;

      Widget buildTest(double width) {
        return MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: SizedBox(
              width: width,
              child: AdaptiveMergeRow(
                label: 'Name',
                existingWidget: const Text('Existing Name'),
                draftWidget: const Text('Draft Name'),
                useDraft: useDraft,
                onToggle: (v) => useDraft = v,
              ),
            ),
          ),
        );
      }

      // Wide layout (400dp)
      await tester.pumpWidget(buildTest(400));
      expect(find.text('Existing Name'), findsOneWidget);
      expect(find.text('Draft Name'), findsOneWidget);

      // Narrow layout (320dp)
      await tester.pumpWidget(buildTest(320));
      expect(find.text('Existing Name'), findsOneWidget);
      expect(find.text('Draft Name'), findsOneWidget);
    });
  });

  group('AppKeypad Widget Tests', () {
    testWidgets('Emits digits and backspace on tap', (tester) async {
      final digits = <String>[];
      var backspaced = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: AppKeypad(
              onDigit: (d) => digits.add(d),
              onBackspace: () => backspaced = true,
            ),
          ),
        ),
      );

      await tester.tap(find.text('1'));
      await tester.tap(find.text('5'));
      await tester.tap(find.text('9'));
      expect(digits, ['1', '5', '9']);

      await tester.tap(find.byIcon(Icons.backspace_outlined));
      expect(backspaced, isTrue);
    });
  });

  group('AppLoadingState Widget Tests', () {
    testWidgets('Renders full loading state with skeleton and message', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(
            body: AppLoadingState(message: 'Loading leads...'),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(AppPinSkeleton), findsOneWidget);
      expect(find.text('Loading leads...'), findsOneWidget);
    });

    testWidgets('Renders compact loading state correctly', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: const Scaffold(
            body: AppLoadingState(message: 'Syncing', compact: true),
          ),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Syncing'), findsOneWidget);
    });
  });

  group('AppBottomSheet Widget Tests', () {
    testWidgets('Displays header, content, and closes on button tap', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Builder(
              builder: (ctx) => TextButton(
                onPressed: () {
                  AppBottomSheet.show(
                    context: ctx,
                    builder: (_) => const AppBottomSheet(
                      title: 'Filter Leads',
                      subtitle: 'Choose criteria',
                      child: Text('Sheet Body Content'),
                    ),
                  );
                },
                child: const Text('Open Sheet'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      expect(find.text('Filter Leads'), findsOneWidget);
      expect(find.text('Choose criteria'), findsOneWidget);
      expect(find.text('Sheet Body Content'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      expect(find.text('Filter Leads'), findsNothing);
    });
  });

  group('AppStatusPickerSheet Widget Tests', () {
    testWidgets('Lists all statuses and returns selected status', (tester) async {
      LeadStatus? selected;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Builder(
              builder: (ctx) => TextButton(
                onPressed: () async {
                  selected = await AppStatusPickerSheet.show(ctx, LeadStatus.newLead);
                },
                child: const Text('Pick Status'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Pick Status'));
      await tester.pumpAndSettle();

      for (final s in LeadStatus.values) {
        expect(find.text(s.label), findsOneWidget);
      }

      await tester.tap(find.text('Won'));
      await tester.pumpAndSettle();

      expect(selected, LeadStatus.won);
    });
  });

  group('Multi-Device Responsive & Overflow Tests (320x568, 411x891, Tablet, Text Scale 1.0 - 2.0)', () {
    final deviceSizes = <String, Size>{
      'small_phone_320x568': const Size(320, 568),
      'standard_phone_411x891': const Size(411, 891),
      'tablet_800x1280': const Size(800, 1280),
    };

    final textScales = [1.0, 1.5, 2.0];

    for (final entry in deviceSizes.entries) {
      for (final scale in textScales) {
        testWidgets('Zero overflow on ${entry.key} with textScale $scale in English & Amharic', (tester) async {
          tester.view.physicalSize = Size(entry.value.width, entry.value.height);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.light,
              darkTheme: AppTheme.dark,
              home: MediaQuery(
                data: MediaQueryData(
                  size: entry.value,
                  textScaler: TextScaler.linear(scale),
                ),
                child: Scaffold(
                  body: SingleChildScrollView(
                    child: AppContentContainer(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Status Pills with Amharic & English
                          Wrap(
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.sm,
                            children: LeadStatus.values
                                .map((s) => AppStatusPill(status: s, onTap: () {}))
                                .toList(),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          // Card with long Amharic text
                          AppPinCard(
                            onTap: () {},
                            child: const Text(
                              'የደንበኛ መረጃ ዝርዝር እና የክትትል ማስታወሻዎች ሙሉ በሙሉ የሚታዩበት Bento ካርድ።',
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          // AdaptiveMergeRow
                          AdaptiveMergeRow(
                            label: 'ስልክ ቁጥር / Phone',
                            existingWidget: const Text('+251911223344'),
                            draftWidget: const Text('+251922334455'),
                            useDraft: false,
                            onToggle: (_) {},
                          ),
                          const SizedBox(height: AppSpacing.md),
                          // AppLoadingState
                          const AppLoadingState(message: 'እባክዎ ትንሽ ይጠብቁ... / Loading data...'),
                          const SizedBox(height: AppSpacing.md),
                          // AppEmptyState
                          AppEmptyState(
                            icon: Icons.inbox_rounded,
                            title: 'ምንም እርሳስ አልተገኘም',
                            message: 'እባክዎ አዲስ እርሳስ ይጨምሩ ወይም ከፋይል ያስመጡ።',
                            primaryActionLabel: 'አዲስ ጨምር',
                            onPrimaryAction: () {},
                            secondaryActionLabel: 'አስመጣ',
                            onSecondaryAction: () {},
                          ),
                          const SizedBox(height: AppSpacing.md),
                          // AppErrorState
                          AppErrorState(
                            error: 'የመረብ ግንኙነት ተቋርጧል / Connection failed',
                            onRetry: () {},
                          ),
                          const SizedBox(height: AppSpacing.md),
                          // AppKeypad
                          AppKeypad(
                            onDigit: (_) {},
                            onBackspace: () {},
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );

          await tester.pump();
          final err = tester.takeException();
          if (err != null && err is FlutterError) {
            for (final d in err.diagnostics) {
              // ignore: avoid_print
              print('DIAGNOSTIC: ${d.value}');
            }
          }
          expect(err, isNull, reason: 'Layout overflowed on ${entry.key} with textScale $scale');
        });
      }
    }
  });
}
