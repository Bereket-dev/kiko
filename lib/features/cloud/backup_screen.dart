import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/providers.dart';
import '../../core/widgets/app_card.dart';
import '../../core/theme/app_tokens.dart';
import 'cloud_backup_service.dart';
import 'cloud_error_messages.dart';
import 'e2e_key_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// BackupScreen — Spark option 1: local encrypted export / import
// ─────────────────────────────────────────────────────────────────────────────

class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  late final CloudBackupService _backupService;

  List<BackupEntry> _history = [];
  bool _historyLoading = false;
  bool _backingUp = false;
  bool _restoring = false;

  static final _dtFormat = DateFormat('d MMM yyyy, HH:mm');

  @override
  void initState() {
    super.initState();
    final settings = ref.read(appSettingsProvider);
    _backupService = CloudBackupService(
      db: ref.read(appDatabaseProvider),
      settings: settings,
      keyService: E2EKeyService(settings),
    );
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    if (!mounted) return;
    setState(() => _historyLoading = true);

    try {
      final entries = await _backupService.listBackups();
      if (!mounted) return;
      setState(() {
        _history = entries.take(3).toList();
        _historyLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _historyLoading = false);
    }
  }

  Future<void> _backupNow() async {
    if (_backingUp) return;
    setState(() => _backingUp = true);

    try {
      final result = await _backupService.runBackup(force: true);

      if (!mounted) return;

      switch (result) {
        case BackupSuccess(:final sizeBytes, :final filePath):
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Backup ready (${_formatSize(sizeBytes)})'),
            ),
          );
          await SharePlus.instance.share(
            ShareParams(
              files: [XFile(filePath, mimeType: 'application/octet-stream')],
              subject: 'Kiko encrypted backup',
              text: 'Encrypted Kiko backup. Keep your recovery code safe.',
            ),
          );
          await _loadHistory();
        case BackupSkipped():
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Up to date — nothing to back up')),
          );
        case BackupFailed(:final reason):
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Backup failed: ${friendlyCloudError(reason)}'),
              backgroundColor: Theme.of(context).colorScheme.errorContainer,
            ),
          );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Backup failed: ${friendlyCloudError(e)}'),
        ),
      );
    } finally {
      if (mounted) setState(() => _backingUp = false);
    }
  }

  Future<void> _restoreEntry(BackupEntry entry) async {
    await _restoreWithSource(filePath: entry.path, label: entry.timestamp);
  }

  Future<void> _restoreFromFile() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['enc'],
      withData: true,
      allowMultiple: false,
    );
    if (picked == null || picked.files.isEmpty) return;

    final file = picked.files.first;
    final blob = file.bytes;
    final path = file.path;
    if ((blob == null || blob.isEmpty) && (path == null || path.isEmpty)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not read the selected backup file')),
      );
      return;
    }

    await _restoreWithSource(
      filePath: path,
      blob: blob == null ? null : Uint8List.fromList(blob),
      label: null,
    );
  }

  Future<void> _restoreWithSource({
    String? filePath,
    Uint8List? blob,
    DateTime? label,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    if (_restoring) return;

    final when = label != null
        ? _dtFormat.format(label.toLocal())
        : 'the selected file';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Restore backup?'),
        content: Text(
          'This will replace ALL current data with the backup from $when.\n\n'
          'This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final recoveryCode = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _RecoveryCodeDialog(),
    );
    if (recoveryCode == null || !mounted) return;

    setState(() => _restoring = true);

    Uint8List dataKey;
    try {
      final settings = ref.read(appSettingsProvider);
      final keyService = E2EKeyService(settings);

      Uint8List? wrappedBlob =
          await keyService.fetchWrappedKeyFromFirestore(user.uid);
      if (wrappedBlob == null) {
        final wrappedKeyB64 = await settings.getWrappedKeyB64();
        if (wrappedKeyB64 != null) {
          wrappedBlob = Uint8List.fromList(base64Decode(wrappedKeyB64));
        }
      }
      if (wrappedBlob == null) {
        throw StateError('No wrapped key found. '
            'Please set up your recovery code before restoring.');
      }

      dataKey = await keyService.unwrapKeyWithRecoveryCode(
        wrappedBlob,
        recoveryCode,
      );
      await keyService.storeDataKey(dataKey);
    } on InvalidRecoveryCodeException {
      if (!mounted) return;
      setState(() => _restoring = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Invalid recovery code')),
      );
      return;
    } catch (e) {
      if (!mounted) return;
      setState(() => _restoring = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to unwrap key: $e')),
      );
      return;
    }

    try {
      await _backupService.restoreBackup(
        dataKey: dataKey,
        filePath: filePath,
        blob: blob,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Restore complete')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Restore failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  static String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final settings = ref.watch(appSettingsProvider);

    final lastBackupMs = settings.lastBackupMs;
    final lastBackupLabel = lastBackupMs != null
        ? _dtFormat.format(
            DateTime.fromMillisecondsSinceEpoch(lastBackupMs).toLocal())
        : 'Never';
    final nextBackupLabel = settings.backupEnabled
        ? 'Daily on this device'
        : 'Manual only';

    return Scaffold(
      appBar: AppBar(title: const Text('Backup & Restore')),
      body: ListView(
        padding: AppSpacing.screenPadding,
        children: [
          AppSectionCard(
            header: 'BACKUP STATUS',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Encrypted backups are saved on this device. Share a copy to '
                  'Drive, Files, or email — cloud Storage is not used on the free plan.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                _StatusRow(
                  icon: Icons.history_outlined,
                  label: 'Last Backup',
                  value: lastBackupLabel,
                ),
                Divider(
                    height: 1,
                    indent: AppSpacing.lg + 30,
                    color: cs.outlineVariant.withValues(alpha: 0.5)),
                _StatusRow(
                  icon: Icons.schedule_outlined,
                  label: 'Automatic',
                  value: nextBackupLabel,
                ),
                const SizedBox(height: AppSpacing.md),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _backingUp ? null : _backupNow,
                    icon: _backingUp
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.ios_share_outlined),
                    label: Text(
                      _backingUp ? 'Exporting…' : 'Export & Share Backup',
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.md),

          AppSectionCard(
            header: 'SETTINGS',
            child: Column(
              children: [
                _ToggleRow(
                  icon: Icons.phone_android_outlined,
                  title: 'Automatic Backup',
                  subtitle: 'Save an encrypted copy on this device daily',
                  value: settings.backupEnabled,
                  onChanged: (v) async {
                    await settings.setBackupEnabled(v);
                    if (v) {
                      await CloudBackupService.schedulePeriodicBackup();
                    } else {
                      await CloudBackupService.cancelPeriodicBackup();
                    }
                    setState(() {});
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.md),

          if (_historyLoading)
            const Padding(
              padding: EdgeInsets.all(AppSpacing.lg),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_history.isNotEmpty)
            AppSectionCard(
              header: 'ON THIS DEVICE',
              child: Column(
                children: [
                  for (int i = 0; i < _history.length; i++) ...[
                    if (i > 0)
                      Divider(
                          height: 1,
                          indent: AppSpacing.lg + 30,
                          color: cs.outlineVariant.withValues(alpha: 0.5)),
                    _BackupHistoryTile(
                      entry: _history[i],
                      onRestore: _restoring
                          ? null
                          : () => _restoreEntry(_history[i]),
                    ),
                  ],
                ],
              ),
            ),

          const SizedBox(height: AppSpacing.md),

          OutlinedButton.icon(
            icon: _restoring
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.folder_open_outlined),
            label: Text(
              _restoring ? 'Restoring…' : 'Restore from File',
            ),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: _restoring ? null : _restoreFromFile,
          ),

          const SizedBox(height: AppSpacing.xl),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _StatusRow
// ─────────────────────────────────────────────────────────────────────────────

class _StatusRow extends StatelessWidget {
  const _StatusRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        children: [
          Icon(icon, size: 20, color: cs.onSurfaceVariant),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
                Text(
                  value,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _ToggleRow
// ─────────────────────────────────────────────────────────────────────────────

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
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final enabled = onChanged != null;
    final opacity = enabled ? 1.0 : 0.45;

    return InkWell(
      onTap: enabled ? () => onChanged!(!value) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Row(
          children: [
            Icon(icon,
                size: 22,
                color: cs.onSurfaceVariant.withValues(alpha: opacity)),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: cs.onSurface.withValues(alpha: opacity),
                    ),
                  ),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant.withValues(alpha: opacity),
                    ),
                  ),
                ],
              ),
            ),
            Switch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _BackupHistoryTile
// ─────────────────────────────────────────────────────────────────────────────

class _BackupHistoryTile extends StatelessWidget {
  const _BackupHistoryTile({
    required this.entry,
    required this.onRestore,
  });

  final BackupEntry entry;
  final VoidCallback? onRestore;

  static final _dtFormat = DateFormat('d MMM yyyy, HH:mm');

  static String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final localTime = entry.timestamp.toLocal();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        children: [
          Icon(Icons.lock_outline, size: 22, color: cs.primary),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _dtFormat.format(localTime),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  _formatSize(entry.sizeBytes),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: onRestore,
            child: const Text('Restore'),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _RecoveryCodeDialog
// ─────────────────────────────────────────────────────────────────────────────

class _RecoveryCodeDialog extends StatefulWidget {
  const _RecoveryCodeDialog();

  @override
  State<_RecoveryCodeDialog> createState() => _RecoveryCodeDialogState();
}

class _RecoveryCodeDialogState extends State<_RecoveryCodeDialog> {
  final TextEditingController _codeCtrl = TextEditingController();
  String? _error;
  bool _obscure = true;

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final code = _codeCtrl.text.trim();
    if (code.isEmpty) {
      setState(() => _error = 'Please enter your recovery code.');
      return;
    }
    Navigator.of(context).pop(code);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Recovery Code'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Enter your recovery code to decrypt the backup.',
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _codeCtrl,
            decoration: InputDecoration(
              labelText: 'Recovery code',
              prefixIcon: const Icon(Icons.vpn_key_outlined),
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscure ? Icons.visibility_off : Icons.visibility,
                ),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
            obscureText: _obscure,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 13,
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Restore'),
        ),
      ],
    );
  }
}
