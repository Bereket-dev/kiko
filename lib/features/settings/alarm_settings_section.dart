import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../../core/widgets/app_card.dart';
import 'alarm_settings_sync.dart';
import 'sound_picker_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// AlarmSettingsSection
// ─────────────────────────────────────────────────────────────────────────────
//
// A self-contained settings section for alarm ring behaviour.
//
// Rows:
//  • Alarm sound    — opens the native ringtone picker; shows current label
//  • Vibration      — toggle
//  • Snooze duration — 5 / 10 / 15 / 20 min bottom-sheet picker
//
// Plugs into SettingsScreen like any other AppSectionCard.
// ─────────────────────────────────────────────────────────────────────────────

const _snoozeDurationOptions = <({int min, String label})>[
  (min: 5,  label: '5 minutes'),
  (min: 10, label: '10 minutes'),
  (min: 15, label: '15 minutes'),
  (min: 20, label: '20 minutes'),
];

class AlarmSettingsSection extends ConsumerStatefulWidget {
  const AlarmSettingsSection({super.key});

  @override
  ConsumerState<AlarmSettingsSection> createState() =>
      _AlarmSettingsSectionState();
}

class _AlarmSettingsSectionState extends ConsumerState<AlarmSettingsSection> {
  final _soundPicker = SoundPickerService();
  bool _pickingSound = false;
  bool _previewing = false;

  @override
  void dispose() {
    // Stop any active preview when the section leaves the tree.
    _soundPicker.stopPreview().ignore();
    super.dispose();
  }

  // ── Preview ───────────────────────────────────────────────────────────────

  Future<void> _onTogglePreview() async {
    if (_previewing) {
      await _soundPicker.stopPreview();
      if (mounted) setState(() => _previewing = false);
      return;
    }
    final settings = ref.read(appSettingsProvider);
    // Resolve what URI to preview based on current mode.
    final String? uri;
    switch (settings.alarmSoundMode) {
      case 'silent':
        return; // nothing to preview
      case 'custom':
        uri = settings.alarmSoundUri;
      default:
        uri = null; // native resolves default alarm URI
    }
    setState(() => _previewing = true);
    try {
      await _soundPicker.previewSound(uri);
      // Auto-stop after 5 seconds so it doesn't ring indefinitely.
      Future<void>.delayed(const Duration(seconds: 5), () async {
        if (!mounted || !_previewing) return;
        await _soundPicker.stopPreview();
        if (mounted) setState(() => _previewing = false);
      });
    } catch (_) {
      if (mounted) setState(() => _previewing = false);
    }
  }

  // ── Sound picker ──────────────────────────────────────────────────────────

  Future<void> _onPickSound() async {
    if (_pickingSound) return;
    // Stop any active preview so it doesn't play through the picker Activity.
    if (_previewing) {
      await _soundPicker.stopPreview();
      if (mounted) setState(() => _previewing = false);
    }
    final settings = ref.read(appSettingsProvider);
    final choice = await AppBottomSheet.show<_SoundChoice>(
      context: context,
      builder: (ctx) => AppBottomSheet(
        title: 'Alarm sound',
        scrollable: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _SheetSelectTile(
              label: 'Default alarm sound',
              selected: settings.alarmSoundMode == 'default',
              onTap: () => Navigator.of(ctx).pop(_SoundChoice.defaultAlarm),
            ),
            _SheetSelectTile(
              label: 'Device ringtone / alarm',
              selected: settings.alarmSoundMode == 'custom',
              onTap: () => Navigator.of(ctx).pop(_SoundChoice.ringtone),
            ),
            _SheetSelectTile(
              label: 'Music from device',
              selected: false,
              onTap: () => Navigator.of(ctx).pop(_SoundChoice.music),
            ),
            _SheetSelectTile(
              label: 'Silent',
              selected: settings.alarmSoundMode == 'silent',
              onTap: () => Navigator.of(ctx).pop(_SoundChoice.silent),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;

    switch (choice) {
      case _SoundChoice.defaultAlarm:
        await _applySound(mode: 'default', uri: null);
      case _SoundChoice.silent:
        await _applySound(mode: 'silent', uri: null);
      case _SoundChoice.ringtone:
        await _pickRingtone();
      case _SoundChoice.music:
        await _pickMusic();
    }
  }

  Future<void> _pickRingtone() async {
    if (_pickingSound) return;
    setState(() => _pickingSound = true);
    try {
      final settings = ref.read(appSettingsProvider);
      final current =
          settings.alarmSoundMode == 'custom' ? settings.alarmSoundUri : null;
      final chosen = await _soundPicker.pickRingtone(currentUri: current);
      if (!mounted || chosen == null) return;
      if (chosen == kAlarmSoundSilentSentinel) {
        await _applySound(mode: 'silent', uri: null);
      } else {
        await _applySound(mode: 'custom', uri: chosen);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open sound picker: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _pickingSound = false);
    }
  }

  Future<void> _pickMusic() async {
    if (_pickingSound) return;
    setState(() => _pickingSound = true);
    try {
      final chosen = await _soundPicker.pickMusic();
      if (!mounted || chosen == null) return;
      await _applySound(mode: 'custom', uri: chosen);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open music picker: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _pickingSound = false);
    }
  }

  Future<void> _applySound({required String mode, String? uri}) async {
    final settings = ref.read(appSettingsProvider);
    await settings.setAlarmSoundMode(mode);
    await settings.setAlarmSoundUri(uri);
    await AlarmSettingsSync.sync(settings);
    if (mounted) setState(() => _previewing = false);
  }

  Future<void> _onResetToDefault() =>
      _applySound(mode: 'default', uri: null);

  // ── Snooze picker ─────────────────────────────────────────────────────────

  Future<void> _onSnoozeDurationChange() async {
    final settings = ref.read(appSettingsProvider);
    final current = settings.alarmSnoozeDurationMin;
    final picked = await AppBottomSheet.show<int>(
      context: context,
      builder: (ctx) => AppBottomSheet(
        title: 'Snooze duration',
        scrollable: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: _snoozeDurationOptions.map((opt) {
            return _SheetSelectTile(
              label: opt.label,
              selected: opt.min == current,
              onTap: () => Navigator.of(ctx).pop(opt.min),
            );
          }).toList(),
        ),
      ),
    );
    if (picked != null && mounted) {
      await settings.setAlarmSnoozeDurationMin(picked);
      await AlarmSettingsSync.sync(settings);
      setState(() {});
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final cs = Theme.of(context).colorScheme;

    return AppSectionCard(
      header: 'ALARMS',
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          // ── Alarm sound ──────────────────────────────────────────────────
          _NavRow(
            icon: Icons.music_note_rounded,
            iconColor: cs.primary,
            title: 'Alarm sound',
            subtitle: _soundLabel(settings.alarmSoundMode, settings.alarmSoundUri),
            onTap: _pickingSound ? null : _onPickSound,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Preview play/stop — hidden in silent mode (nothing to hear).
                if (settings.alarmSoundMode != 'silent')
                  IconButton(
                    icon: Icon(
                      _previewing
                          ? Icons.stop_circle_outlined
                          : Icons.play_circle_outline_rounded,
                      size: 22,
                      color: _previewing ? cs.primary : cs.onSurfaceVariant,
                    ),
                    tooltip: _previewing ? 'Stop preview' : 'Preview sound',
                    onPressed: _onTogglePreview,
                  ),
                // Reset to default — only shown when a custom/silent choice is active.
                if (settings.alarmSoundMode != 'default')
                  IconButton(
                    icon: Icon(Icons.refresh_rounded,
                        size: 18, color: cs.onSurfaceVariant),
                    tooltip: 'Use default alarm sound',
                    onPressed: _onResetToDefault,
                  ),
              ],
            ),
          ),
          const _Divider(),

          // ── Vibration ────────────────────────────────────────────────────
          _ToggleRow(
            icon: Icons.vibration_rounded,
            title: 'Vibration',
            subtitle: 'Vibrate when alarm fires',
            value: settings.alarmVibrationEnabled,
            onChanged: (v) async {
              await settings.setAlarmVibrationEnabled(v);
              await AlarmSettingsSync.sync(settings);
              setState(() {});
            },
          ),
          const _Divider(),

          // ── Snooze duration ───────────────────────────────────────────────
          _NavRow(
            icon: Icons.snooze_rounded,
            iconColor: cs.primary,
            title: 'Snooze duration',
            subtitle: _snoozeLabel(settings.alarmSnoozeDurationMin),
            onTap: _onSnoozeDurationChange,
          ),
        ],
      ),
    );
  }

  static String _soundLabel(String mode, String? uri) {
    return switch (mode) {
      'silent' => 'Silent',
      'custom' => uri != null ? 'Custom sound' : 'Custom (not set)',
      _ => 'Default alarm sound',
    };
  }

  static String _snoozeLabel(int minutes) {
    for (final opt in _snoozeDurationOptions) {
      if (opt.min == minutes) return opt.label;
    }
    return '$minutes minutes';
  }
}

enum _SoundChoice { defaultAlarm, ringtone, music, silent }

// ─────────────────────────────────────────────────────────────────────────────
// Private widgets
// ─────────────────────────────────────────────────────────────────────────────

class _Divider extends StatelessWidget {
  const _Divider();
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Divider(
      height: 1,
      thickness: 1,
      color: cs.outlineVariant.withValues(alpha: 0.5),
    );
  }
}

class _NavRow extends StatelessWidget {
  const _NavRow({
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.iconColor,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Color? iconColor;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(minHeight: AppSpacing.minTouchTarget),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.md,
            ),
            child: Row(
              children: [
                Icon(icon, size: 20, color: iconColor ?? cs.onSurfaceVariant),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: cs.onSurface,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: cs.onSurfaceVariant),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailing != null) trailing!,
                if (onTap != null && trailing == null)
                  Icon(Icons.chevron_right_rounded,
                      color: cs.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return ConstrainedBox(
      constraints:
          const BoxConstraints(minHeight: AppSpacing.minTouchTarget),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: cs.primary),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            Switch.adaptive(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

class _SheetSelectTile extends StatelessWidget {
  const _SheetSelectTile({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadii.borderMd,
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(minHeight: AppSpacing.minTouchTarget),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.md,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight:
                          selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
                if (selected)
                  Icon(Icons.check_rounded, size: 20, color: cs.primary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
