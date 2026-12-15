import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kiko/core/pigeon/api_shims.dart';
import 'package:kiko/core/pigeon/permissions_api.g.dart';
import 'package:kiko/features/settings/permission_status_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakePermissionsApi fake;
  late ProviderContainer container;

  setUp(() {
    fake = FakePermissionsApi();
    container = ProviderContainer(
      overrides: [
        permissionsApiProvider.overrideWithValue(fake),
      ],
    );
    addTearDown(container.dispose);
  });

  test('permissionStatusProvider mirrors FakePermissionsApi snapshot', () async {
    fake.status = PermissionStatus(
      hasCallScreening: true,
      hasOverlay: false,
      hasCallLog: true,
      hasPhoneState: false,
      hasNotifications: true,
      hasBatteryOptimizationExempt: false,
      hasAudioAccess: false,
      hasExactAlarms: false,
    );

    final status = await container.read(permissionStatusProvider.future);
    expect(status.hasCallScreening, isTrue);
    expect(status.hasOverlay, isFalse);
    expect(status.hasCallLog, isTrue);
    expect(status.hasPhoneState, isFalse);
    expect(status.hasNotifications, isTrue);
    expect(status.hasBatteryOptimizationExempt, isFalse);
  });

  test('requestOverlay grants then refreshes from Android snapshot', () async {
    await container.read(permissionStatusProvider.future);
    final controller = container.read(permissionStatusProvider.notifier);

    expect(fake.status.hasOverlay, isFalse);
    final granted = await controller.requestOverlay();
    expect(granted, isTrue);
    expect(fake.status.hasOverlay, isTrue);

    final status = container.read(permissionStatusProvider).valueOrNull;
    expect(status?.hasOverlay, isTrue);
  });

  test('denied request returns false without synthesizing grant', () async {
    fake.grantOnRequest = false;
    await container.read(permissionStatusProvider.future);
    final controller = container.read(permissionStatusProvider.notifier);

    final granted = await controller.requestCallLog();
    expect(granted, isFalse);
    expect(fake.status.hasCallLog, isFalse);
  });

  test('bridgeHealthProvider reports healthy when check succeeds', () async {
    await container.read(permissionStatusProvider.future);
    final health = container.read(bridgeHealthProvider).asData?.value;
    expect(health?.healthy, isTrue);
    expect(health?.permissionStatus, isNotNull);
  });

  test('openAppSettings delegates to native API', () async {
    await container.read(permissionStatusProvider.future);
    await container.read(permissionStatusProvider.notifier).openAppSettings();
    expect(fake.openAppSettingsCalled, isTrue);
  });
}
