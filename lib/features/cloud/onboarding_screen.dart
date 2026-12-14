import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/theme/app_tokens.dart';
import '../security/pin_setup_screen.dart';
import '../settings/permissions_wizard_screen.dart';
import 'cloud_auth_service.dart';
import 'cloud_backup_service.dart';
import 'cloud_device_service.dart';
import 'e2e_key_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Step indices
// ─────────────────────────────────────────────────────────────────────────────

const _kStepLanguage = 0;
const _kStepAccount = 1;
const _kStepRecovery = 2;
const _kStepPin = 3;
const _kStepDone = 5;
const _kTotalSteps = 6;

// ─────────────────────────────────────────────────────────────────────────────
// OnboardingScreen
// ─────────────────────────────────────────────────────────────────────────────

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key, required this.onComplete});

  final VoidCallback onComplete;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  PageController? _pageController;
  int _currentStep = _kStepLanguage;
  bool _ready = false;

  /// True when the user only needs to sign back in after an explicit logout.
  bool _signInOnly = false;

  // Lazily-created service instances (wired to providers in task 10).
  late final CloudAuthService _authService = CloudAuthService();
  late final E2EKeyService _keyService =
      E2EKeyService(ref.read(appSettingsProvider));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrapStartStep());
  }

  Future<void> _bootstrapStartStep() async {
    final settings = ref.read(appSettingsProvider);
    _signInOnly = settings.onboardingComplete && settings.needsSignIn;

    var step = _kStepLanguage;

    if (_signInOnly) {
      // After explicit logout: account → recovery → done.
      step = _authService.currentUser != null ? _kStepRecovery : _kStepAccount;
    } else {
      if (settings.languageChosen) {
        step = _kStepAccount;
      }
      final user = _authService.currentUser;
      if (step == _kStepAccount && user != null && user.emailVerified) {
        step = _kStepRecovery;
      }
      if (step == _kStepRecovery) {
        final hasLocalKey = await settings.getDataKeyB64() != null;
        if (hasLocalKey) {
          step = _kStepPin;
        }
      }
    }

    if (!mounted) return;
    // Create controller with the correct page so we never flash / stick on a
    // skipped step (jumpToPage before attach left a blank language page).
    _pageController?.dispose();
    _pageController = PageController(initialPage: step);
    setState(() {
      _currentStep = step;
      _ready = true;
    });
  }

  @override
  void dispose() {
    _pageController?.dispose();
    super.dispose();
  }

  // ── Navigation ─────────────────────────────────────────────────────────────

  void _goTo(int step) {
    if (step < 0 || step >= _kTotalSteps) return;
    final controller = _pageController;
    if (controller == null) return;
    setState(() => _currentStep = step);
    controller.animateToPage(
      step,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOut,
    );
  }

  void _advance() {
    if (_signInOnly) {
      // Account → recovery → done (skip pin / permissions on re-auth).
      if (_currentStep == _kStepAccount) {
        _goTo(_kStepRecovery);
        return;
      }
      if (_currentStep == _kStepRecovery) {
        _goTo(_kStepDone);
        return;
      }
    }
    _goTo(_currentStep + 1);
  }

  /// Skip cloud account + recovery (C-01 offline path) → PIN step.
  void _skipCloud() {
    if (_signInOnly) {
      _goTo(_kStepDone);
      return;
    }
    _goTo(_kStepPin);
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return PopScope(
      // Disable Android back gesture on early steps (Language, Account, Recovery).
      canPop: _currentStep >= _kStepPin,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: PageView(
                  controller: _pageController,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _LanguageStep(onAdvance: _advance),
                    _AccountStep(
                      authService: _authService,
                      onAdvance: _advance,
                      onSkip: _skipCloud,
                      allowSkip: !_signInOnly,
                    ),
                    _RecoveryStep(
                      authService: _authService,
                      keyService: _keyService,
                      onAdvance: _advance,
                      onSkip: _advance,
                    ),
                    _PinStep(onAdvance: _advance),
                    _PermissionsStep(onAdvance: _advance),
                    _DoneStep(
                      onComplete: widget.onComplete,
                      signInOnly: _signInOnly,
                    ),
                  ],
                ),
              ),
              if (_currentStep < _kStepDone)
                _StepDots(
                  total: _kTotalSteps - 1, // hide Done from dot count
                  current: _currentStep,
                ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Step 0 — Language
// ─────────────────────────────────────────────────────────────────────────────

class _LanguageStep extends ConsumerStatefulWidget {
  const _LanguageStep({required this.onAdvance});

  final VoidCallback onAdvance;

  @override
  ConsumerState<_LanguageStep> createState() => _LanguageStepState();
}

class _LanguageStepState extends ConsumerState<_LanguageStep> {
  Future<void> _select(String code) async {
    final settings = ref.read(appSettingsProvider);
    await settings.setLanguage(code);
    ref.read(localePrefProvider.notifier).state = code;
    widget.onAdvance();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    // Bootstrap already skips this step when language is chosen. Never
    // auto-advance from here — PageView can mount adjacent pages and that
    // used to skip the account step (or leave a blank SizedBox.shrink).
    if (ref.read(appSettingsProvider).languageChosen) {
      return const Center(child: CircularProgressIndicator());
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.language_outlined, size: 72, color: cs.primary),
          const SizedBox(height: AppSpacing.xl),
          Text(
            'Welcome to Kiko',
            style: theme.textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Choose your language',
            style: theme.textTheme.titleMedium?.copyWith(
              color: cs.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'ቋንቋዎን ይምረጡ',
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: cs.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.xxl),
          _LangButton(
            label: 'English',
            onPressed: () => _select('en'),
          ),
          const SizedBox(height: AppSpacing.lg),
          _LangButton(
            label: 'አማርኛ (Amharic)',
            onPressed: () => _select('am'),
          ),
        ],
      ),
    );
  }
}

class _LangButton extends StatelessWidget {
  const _LangButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: FilledButton.tonal(
        style: FilledButton.styleFrom(
          textStyle: Theme.of(context).textTheme.titleMedium,
          shape: const RoundedRectangleBorder(
            borderRadius: AppRadii.borderLg,
          ),
        ),
        onPressed: onPressed,
        child: Text(label),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Step 1 — Account (Create / Sign In)
// ─────────────────────────────────────────────────────────────────────────────

class _AccountStep extends ConsumerStatefulWidget {
  const _AccountStep({
    required this.authService,
    required this.onAdvance,
    required this.onSkip,
    this.allowSkip = true,
  });

  final CloudAuthService authService;
  final VoidCallback onAdvance;
  final VoidCallback onSkip;
  final bool allowSkip;

  @override
  ConsumerState<_AccountStep> createState() => _AccountStepState();
}

class _AccountStepState extends ConsumerState<_AccountStep>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController =
      TabController(length: 2, vsync: this);

  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _loading = false;
  String? _error;

  // Shown after successful sign-up, waiting for email verification.
  bool _awaitingVerification = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeSkipIfSignedIn());
  }

  Future<void> _maybeSkipIfSignedIn() async {
    final user = widget.authService.currentUser;
    if (user == null) return;
    try {
      await user.reload();
    } catch (_) {
      // Offline / transient — still trust the cached session if verified.
    }
    final refreshed = widget.authService.currentUser;
    if (refreshed != null && refreshed.emailVerified) {
      final email = refreshed.email;
      if (email != null) {
        await ref.read(appSettingsProvider).setCloudUserEmail(email);
      }
      await ref.read(appSettingsProvider).setNeedsSignIn(false);
      if (mounted) widget.onAdvance();
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  void _clearError() {
    if (_error != null) setState(() => _error = null);
  }

  // ── Create Account ─────────────────────────────────────────────────────────

  Future<void> _onCreateAccount() async {
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;
    final confirm = _confirmCtrl.text;

    if (email.isEmpty || password.isEmpty) {
      setState(() => _error = 'Please fill in all fields.');
      return;
    }
    if (password != confirm) {
      setState(() => _error = 'Passwords do not match.');
      return;
    }
    if (password.length < 6) {
      setState(() => _error = 'Password must be at least 6 characters.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      await widget.authService.signUp(email, password);
      await ref.read(appSettingsProvider).setCloudUserEmail(email);
      if (mounted) setState(() => _awaitingVerification = true);
    } on CloudAuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'An unexpected error occurred.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ── Sign In ────────────────────────────────────────────────────────────────

  Future<void> _onSignIn() async {
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;

    if (email.isEmpty || password.isEmpty) {
      setState(() => _error = 'Please fill in all fields.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      await widget.authService.signIn(email, password);
      final settings = ref.read(appSettingsProvider);
      await settings.setCloudUserEmail(email);
      await settings.setNeedsSignIn(false);
      // signIn() throws if email not verified, so reaching here means verified.
      if (mounted) widget.onAdvance();
    } on CloudAuthException catch (e) {
      if (mounted) {
        if (e.code == 'email-not-verified') {
          setState(() {
            _awaitingVerification = true;
            _error = null;
          });
        } else {
          setState(() => _error = e.message);
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'An unexpected error occurred.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ── Resend verification ────────────────────────────────────────────────────

  Future<void> _onResend() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await widget.authService.sendVerificationEmail();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Verification email sent.')),
        );
      }
    } on CloudAuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ── Check if verified now ──────────────────────────────────────────────────

  Future<void> _onCheckVerification() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // Reload the Firebase user to get fresh emailVerified status.
      await widget.authService.currentUser?.reload();
      if (widget.authService.isEmailVerified) {
        final email = widget.authService.currentUser?.email;
        if (email != null) {
          await ref.read(appSettingsProvider).setCloudUserEmail(email);
        }
        await ref.read(appSettingsProvider).setNeedsSignIn(false);
        if (mounted) widget.onAdvance();
      } else {
        if (mounted) {
          setState(() =>
              _error = 'Email not verified yet. Please check your inbox.');
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Failed to check verification.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    if (_awaitingVerification) {
      return _VerificationWaiting(
        email: _emailCtrl.text.trim(),
        loading: _loading,
        error: _error,
        onResend: _onResend,
        onCheckVerification: _onCheckVerification,
        onBack: () => setState(() {
          _awaitingVerification = false;
          _error = null;
        }),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: AppSpacing.xxl),
          Text(
            'Sign In or Create Account',
            style: theme.textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Cloud backup keeps your leads safe across devices',
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.lg),

          // ── Tabs ───────────────────────────────────────────────────────────
          TabBar(
            controller: _tabController,
            onTap: (_) => _clearError(),
            tabs: const [
              Tab(text: 'Create Account'),
              Tab(text: 'Sign In'),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),

          // ── Email field ────────────────────────────────────────────────────
          TextField(
            controller: _emailCtrl,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autocorrect: false,
            onChanged: (_) => _clearError(),
            decoration: const InputDecoration(
              labelText: 'Email',
              hintText: 'e.g. abebe@example.com',
              prefixIcon: Icon(Icons.email_outlined),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),

          // ── Password field ─────────────────────────────────────────────────
          TextField(
            controller: _passwordCtrl,
            obscureText: _obscurePassword,
            textInputAction: TextInputAction.next,
            onChanged: (_) => _clearError(),
            decoration: InputDecoration(
              labelText: 'Password',
              hintText: 'Min. 8 characters',
              prefixIcon: const Icon(Icons.lock_outline),
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
          ),

          // ── Confirm Password (Create only) ─────────────────────────────────
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            child: ListenableBuilder(
              listenable: _tabController,
              builder: (context, _) {
                if (_tabController.index != 0) return const SizedBox.shrink();
                return Column(
                  children: [
                    const SizedBox(height: AppSpacing.lg),
                    TextField(
                      controller: _confirmCtrl,
                      obscureText: _obscureConfirm,
                      textInputAction: TextInputAction.done,
                      onChanged: (_) => _clearError(),
                      onSubmitted: (_) => _onCreateAccount(),
                      decoration: InputDecoration(
                        labelText: 'Confirm Password',
                        prefixIcon: const Icon(Icons.lock_outline),
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscureConfirm
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () =>
                              setState(() => _obscureConfirm = !_obscureConfirm),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),

          // ── Error ──────────────────────────────────────────────────────────
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              _error!,
              style: theme.textTheme.bodySmall?.copyWith(color: cs.error),
              textAlign: TextAlign.center,
            ),
          ],

          const SizedBox(height: AppSpacing.lg),

          // ── Action button ──────────────────────────────────────────────────
          ListenableBuilder(
            listenable: _tabController,
            builder: (context, _) {
              final isCreate = _tabController.index == 0;
              return FilledButton(
                onPressed: _loading
                    ? null
                    : isCreate
                        ? _onCreateAccount
                        : _onSignIn,
                child: _loading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(isCreate ? 'Create Account' : 'Sign In'),
              );
            },
          ),
          ListenableBuilder(
            listenable: _tabController,
            builder: (context, _) {
              if (_tabController.index != 0) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: Text(
                  "We'll send a verification email to confirm your address",
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              );
            },
          ),
          if (widget.allowSkip)
            TextButton(
              onPressed: _loading ? null : widget.onSkip,
              child: Text(
                'Skip for now',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
            ),
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Awaiting-verification sub-widget
// ─────────────────────────────────────────────────────────────────────────────

class _VerificationWaiting extends StatelessWidget {
  const _VerificationWaiting({
    required this.email,
    required this.loading,
    required this.error,
    required this.onResend,
    required this.onCheckVerification,
    required this.onBack,
  });

  final String email;
  final bool loading;
  final String? error;
  final VoidCallback onResend;
  final VoidCallback onCheckVerification;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.mark_email_unread_outlined, size: 72, color: cs.primary),
          const SizedBox(height: 24),
          Text(
            'Check Your Email',
            style: theme.textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          Text(
            'A verification link has been sent to\n$email\n\nOpen it, then come back and tap Continue.',
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: cs.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
          if (error != null) ...[
            const SizedBox(height: 12),
            Text(
              error!,
              style: theme.textTheme.bodySmall?.copyWith(color: cs.error),
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: 32),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: loading ? null : onCheckVerification,
              child: loading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Continue'),
            ),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: loading ? null : onResend,
            child: const Text('Resend Email'),
          ),
          TextButton(
            onPressed: onBack,
            child: const Text('← Back'),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Step 2 — Consent & Recovery Code
// ─────────────────────────────────────────────────────────────────────────────

class _RecoveryStep extends ConsumerStatefulWidget {
  const _RecoveryStep({
    required this.authService,
    required this.keyService,
    required this.onAdvance,
    required this.onSkip,
  });

  final CloudAuthService authService;
  final E2EKeyService keyService;
  final VoidCallback onAdvance;
  final VoidCallback onSkip;

  @override
  ConsumerState<_RecoveryStep> createState() => _RecoveryStepState();
}

class _RecoveryStepState extends ConsumerState<_RecoveryStep> {
  /// `true` when Firestore already has a wrapped key (second-device path).
  bool _isRestore = false;
  String? _recoveryCode;
  final _restoreCodeCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();

  bool _loading = false;
  bool _initializing = true;
  String? _error;
  bool _savedChecked = false;

  /// OTP stage for second device when another device is already registered.
  bool _needsOtp = false;
  String? _otpToken;
  bool _otpSent = false;

  late final CloudDeviceService _deviceService =
      CloudDeviceService(ref.read(appSettingsProvider));

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  @override
  void dispose() {
    _restoreCodeCtrl.dispose();
    _otpCtrl.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    setState(() {
      _initializing = true;
      _error = null;
    });
    try {
      final settings = ref.read(appSettingsProvider);
      final userId = widget.authService.currentUser?.uid;
      if (userId == null) throw Exception('Not signed in.');

      // Same device already unlocked — never re-ask for the recovery code.
      final localKey = await settings.getDataKeyB64();
      if (localKey != null) {
        await settings.setBackupEnabled(true);
        await _registerThisDevice(userId);
        await CloudBackupService.schedulePeriodicBackup();
        if (mounted) widget.onAdvance();
        return;
      }

      final existing =
          await widget.keyService.fetchWrappedKeyFromFirestore(userId);
      if (existing != null) {
        // Another/new device — unlock with existing recovery code.
        List<DeviceInfo> devices = const [];
        try {
          devices = await _deviceService.listDevices(userId);
        } catch (e) {
          debugPrint('[Onboarding] listDevices failed: $e');
        }

        // Device id already registered but local key missing (cleared storage):
        // still need the recovery code — fall through to restore UI.
        if (!mounted) return;
        setState(() {
          _isRestore = true;
          // Email OTP needs Cloud Functions (Blaze). On Spark, Auth is enough.
          _needsOtp = CloudDeviceService.emailOtpRequired && devices.isNotEmpty;
          _initializing = false;
        });
        return;
      }

      // First device — generate a fresh recovery code.
      final code = await widget.keyService.generateRecoveryCode();
      if (!mounted) return;
      setState(() {
        _isRestore = false;
        _recoveryCode = code;
        _initializing = false;
      });
    } catch (e, stack) {
      if (kDebugMode) {
        debugPrint(
          '[Onboarding] Failed to prepare encryption setup: $e\n$stack',
        );
      }
      if (!mounted) return;
      setState(() {
        _error = 'Failed to prepare encryption setup.\n$e';
        _initializing = false;
      });
    }
  }

  Future<void> _onCopy() async {
    if (_recoveryCode == null) return;
    await Clipboard.setData(ClipboardData(text: _recoveryCode!));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Recovery code copied to clipboard.')),
      );
    }
  }

  Future<void> _registerThisDevice(String userId) async {
    final settings = ref.read(appSettingsProvider);
    final deviceId = await settings.getOrCreateDeviceId();
    final deviceName = Platform.isAndroid
        ? 'Android device'
        : (Platform.isIOS ? 'iOS device' : 'Device');
    try {
      await _deviceService.registerDevice(
        userId: userId,
        deviceId: deviceId,
        deviceName: deviceName,
      );
      final devices = await _deviceService.listDevices(userId);
      await settings.setDevicesRegistered(devices.length);
    } on DeviceAlreadyRegisteredException {
      // Already registered — fine.
    } catch (e) {
      debugPrint('[Onboarding] registerDevice failed: $e');
      await settings.setDevicesRegistered(1);
    }
  }

  Future<void> _sendOtp() async {
    final email = widget.authService.currentUser?.email;
    if (email == null) {
      setState(() => _error = 'No email on the signed-in account.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final token = await _deviceService.requestOtp(email);
      if (!mounted) return;
      setState(() {
        _otpToken = token;
        _otpSent = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('OTP sent to $email')),
      );
    } catch (e) {
      if (mounted) setState(() => _error = 'Failed to send OTP.\n$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _onContinueFirstDevice() async {
    if (_recoveryCode == null) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final settings = ref.read(appSettingsProvider);
      final userId = widget.authService.currentUser?.uid;
      if (userId == null) throw Exception('Not signed in.');

      final dataKey = await widget.keyService.getOrCreateDataKey();
      final wrapped = await widget.keyService
          .wrapKeyWithRecoveryCode(dataKey, _recoveryCode!);
      await widget.keyService.storeWrappedKeyInFirestore(userId, wrapped);
      await widget.keyService.saveRecoveryCodeHashLocally(_recoveryCode!);
      await settings.setBackupEnabled(true);
      await _registerThisDevice(userId);
      await CloudBackupService.schedulePeriodicBackup();

      if (mounted) widget.onAdvance();
    } catch (e) {
      if (mounted) {
        setState(() =>
            _error = 'Failed to protect your data. Please try again.\n$e');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _onContinueRestore() async {
    final code = _restoreCodeCtrl.text.trim();
    if (code.isEmpty) {
      setState(() => _error = 'Enter your recovery code.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final settings = ref.read(appSettingsProvider);
      final userId = widget.authService.currentUser?.uid;
      if (userId == null) throw Exception('Not signed in.');

      if (_needsOtp) {
        if (!_otpSent || _otpToken == null) {
          setState(() => _error = 'Send and enter the email OTP first.');
          return;
        }
        final otpCode = _otpCtrl.text.trim();
        if (otpCode.isEmpty) {
          setState(() => _error = 'Enter the OTP from your email.');
          return;
        }
        await _deviceService.verifyOtp(
          otpToken: _otpToken!,
          otpCode: otpCode,
        );
      }

      final wrapped =
          await widget.keyService.fetchWrappedKeyFromFirestore(userId);
      if (wrapped == null) {
        throw Exception('No wrapped key found for this account.');
      }

      final dataKey =
          await widget.keyService.unwrapKeyWithRecoveryCode(wrapped, code);
      await widget.keyService.storeDataKey(dataKey);
      await widget.keyService.saveRecoveryCodeHashLocally(code);
      await settings.setBackupEnabled(true);
      await _registerThisDevice(userId);
      await CloudBackupService.schedulePeriodicBackup();

      if (mounted) widget.onAdvance();
    } on InvalidRecoveryCodeException {
      if (mounted) setState(() => _error = 'Incorrect recovery code.');
    } on InvalidOtpException {
      if (mounted) setState(() => _error = 'Invalid or expired OTP.');
    } on MaxDevicesException {
      if (mounted) {
        setState(() => _error =
            'Maximum of ${CloudDeviceService.maxDevices} devices reached. '
            'Remove a device from another copy of Kiko, then try again.');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Failed to unlock this account.\n$e');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    if (_initializing) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_isRestore) {
      return _buildRestore(theme, cs);
    }
    return _buildFirstDevice(theme, cs);
  }

  Widget _buildFirstDevice(ThemeData theme, ColorScheme cs) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: AppSpacing.xxl),
          Text(
            'Protect Your Data',
            style: theme.textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            "Save this recovery code. You'll need it to restore your data "
            'on a new device.',
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (_error != null && _recoveryCode == null)
            Column(
              children: [
                Text(
                  _error!,
                  style: theme.textTheme.bodySmall?.copyWith(color: cs.error),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.md),
                TextButton(
                  onPressed: _bootstrap,
                  child: const Text('Retry'),
                ),
              ],
            )
          else if (_recoveryCode != null)
            _RecoveryCodeBox(
              code: _recoveryCode!,
              onCopy: _onCopy,
            ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Checkbox(
                value: _savedChecked,
                onChanged: _recoveryCode == null
                    ? null
                    : (v) => setState(() => _savedChecked = v ?? false),
              ),
              Expanded(
                child: GestureDetector(
                  onTap: _recoveryCode == null
                      ? null
                      : () => setState(() => _savedChecked = !_savedChecked),
                  child: Text(
                    'I have saved my recovery code',
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ),
            ],
          ),
          if (_error != null && _recoveryCode != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              _error!,
              style: theme.textTheme.bodySmall?.copyWith(color: cs.error),
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          FilledButton(
            onPressed: (_savedChecked && !_loading && _recoveryCode != null)
                ? _onContinueFirstDevice
                : null,
            child: _loading
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Continue'),
          ),
          TextButton(
            onPressed: _loading ? null : widget.onSkip,
            child: Text(
              'Skip for now',
              style: theme.textTheme.labelLarge?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }

  Widget _buildRestore(ThemeData theme, ColorScheme cs) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: AppSpacing.xxl),
          Icon(Icons.lock_open_outlined, size: 56, color: cs.primary),
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Unlock Your Data',
            style: theme.textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'This account already has an encrypted backup key. Enter the '
            'recovery code you saved when you first set up Kiko.'
            '${_needsOtp ? '\n\nBecause another device is registered, we will '
                'also email you a one-time code.' : ''}',
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: cs.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.xl),
          TextField(
            controller: _restoreCodeCtrl,
            autocorrect: false,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'Recovery code',
              hintText: 'XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.vpn_key_outlined),
            ),
          ),
          if (_needsOtp) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _otpCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Email OTP',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.pin_outlined),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: _loading ? null : _sendOtp,
                  child: Text(_otpSent ? 'Resend' : 'Send OTP'),
                ),
              ],
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: theme.textTheme.bodySmall?.copyWith(color: cs.error),
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _loading ? null : _onContinueRestore,
            child: _loading
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Unlock & Continue'),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Recovery code display widget
// ─────────────────────────────────────────────────────────────────────────────

class _RecoveryCodeBox extends StatelessWidget {
  const _RecoveryCodeBox({required this.code, required this.onCopy});

  final String code;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerLowest,
        borderRadius: AppRadii.borderXl,
        border: Border.all(color: cs.outlineVariant),
      ),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'RECOVERY CODE',
            style: theme.textTheme.labelSmall?.copyWith(
              color: cs.onSurfaceVariant,
              letterSpacing: 1.2,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest,
              borderRadius: AppRadii.borderLg,
            ),
            child: SelectableText(
              code,
              style: theme.textTheme.titleMedium?.copyWith(
                fontFamily: 'monospace',
                letterSpacing: 1.4,
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          FilledButton.tonalIcon(
            onPressed: onCopy,
            icon: const Icon(Icons.content_copy_rounded, size: 18),
            label: const Text('Copy Code'),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline_rounded,
                  size: 18, color: cs.onSurfaceVariant),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Store this somewhere safe. Without it, encrypted data '
                  'cannot be recovered.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Step 3 — PIN Setup (skippable)
// ─────────────────────────────────────────────────────────────────────────────

class _PinStep extends StatefulWidget {
  const _PinStep({required this.onAdvance});

  final VoidCallback onAdvance;

  @override
  State<_PinStep> createState() => _PinStepState();
}

class _PinStepState extends State<_PinStep> {
  bool _inPinSetup = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    if (_inPinSetup) {
      return PinSetupScreen(
        isChanging: false,
        allowSkip: true,
        onComplete: () {
          setState(() => _inPinSetup = false);
          widget.onAdvance();
        },
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.lock_outline_rounded, size: 72, color: cs.primary),
          const SizedBox(height: AppSpacing.xl),
          Text(
            'Add a Lock',
            style: theme.textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Set a 4-digit PIN to prevent unauthorised access to your leads '
            'and call data.',
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: cs.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.xxl),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => setState(() => _inPinSetup = true),
              child: const Text('Set Up PIN'),
            ),
          ),
          TextButton(
            onPressed: widget.onAdvance,
            child: Text(
              'Skip',
              style: theme.textTheme.labelLarge?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Step 4 — Permissions (skippable)
// ─────────────────────────────────────────────────────────────────────────────

class _PermissionsStep extends ConsumerStatefulWidget {
  const _PermissionsStep({required this.onAdvance});

  final VoidCallback onAdvance;

  @override
  ConsumerState<_PermissionsStep> createState() => _PermissionsStepState();
}

class _PermissionsStepState extends ConsumerState<_PermissionsStep> {
  bool _inWizard = false;
  bool _checkedExisting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _skipIfAlreadyGranted());
  }

  Future<void> _skipIfAlreadyGranted() async {
    if (_checkedExisting) return;
    _checkedExisting = true;
    try {
      final status =
          await ref.read(permissionStatusProvider.notifier).refresh(quiet: true);
      final requiredOk = status.hasCallScreening && status.hasOverlay;
      if (requiredOk && mounted) {
        widget.onAdvance();
      }
    } catch (_) {
      // Stay on the step if status cannot be read.
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    if (_inWizard) {
      // Wrap in a Navigator-like override so PermissionsWizardScreen's
      // context.pop() falls back to our callback.
      return _WizardWrapper(
        child: PermissionsWizardScreen(
          key: const ValueKey('permissions-wizard'),
          embedded: true,
        ),
        onDone: () {
          setState(() => _inWizard = false);
          widget.onAdvance();
        },
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: AppSpacing.xxl),
          Text(
            'Allow Permissions',
            style: theme.textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Kiko works best with these permissions. You can change them in '
            'Settings.',
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.lg),
          _PermissionRow(
            icon: Icons.phone_in_talk_rounded,
            title: 'Call Screening',
            subtitle: "See who's calling in real time",
            required: true,
          ),
          _PermissionRow(
            icon: Icons.layers_rounded,
            title: 'Display Over Apps',
            subtitle: 'Show live caller card during calls',
            required: true,
          ),
          _PermissionRow(
            icon: Icons.history_rounded,
            title: 'Call Log Access',
            subtitle: 'Enrich call history with lead info',
          ),
          _PermissionRow(
            icon: Icons.notifications_rounded,
            title: 'Notifications',
            subtitle: 'Reminders and follow-up alerts',
          ),
          const SizedBox(height: AppSpacing.lg),
          // ── Recording consent ──────────────────────────────────────────
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, size: 18, color: cs.onSurfaceVariant),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  'Kiko does not record calls. It links to your phone\'s '
                  'built-in call recordings. You are responsible for '
                  'complying with local recording consent laws.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          FilledButton(
            onPressed: () => setState(() => _inWizard = true),
            child: const Text('Grant Permissions'),
          ),
          TextButton(
            onPressed: widget.onAdvance,
            child: Text(
              'Skip for Now',
              style: theme.textTheme.labelLarge?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }
}

class _PermissionRow extends StatelessWidget {
  const _PermissionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.required = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool required;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.8)),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: cs.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 20, color: cs.primary),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (required)
            Text(
              'Required',
              style: theme.textTheme.labelSmall?.copyWith(
                color: cs.error,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
  }
}

/// Wraps [PermissionsWizardScreen] in a local [Navigator] so that
/// [context.pop()] inside the wizard pops back to us rather than the app
/// root, and calls [onDone] when the wizard finishes.
class _WizardWrapper extends StatefulWidget {
  const _WizardWrapper({required this.child, required this.onDone});

  final Widget child;
  final VoidCallback onDone;

  @override
  State<_WizardWrapper> createState() => _WizardWrapperState();
}

class _WizardWrapperState extends State<_WizardWrapper> {
  final _navigatorKey = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          final nav = _navigatorKey.currentState;
          if (nav != null && nav.canPop()) {
            nav.pop();
          } else {
            widget.onDone();
          }
        }
      },
      child: Navigator(
        key: _navigatorKey,
        onGenerateRoute: (_) => MaterialPageRoute(
          builder: (_) => widget.child,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Step 5 — Done
// ─────────────────────────────────────────────────────────────────────────────

class _DoneStep extends ConsumerWidget {
  const _DoneStep({
    required this.onComplete,
    this.signInOnly = false,
  });

  final VoidCallback onComplete;
  final bool signInOnly;

  Future<void> _finish(BuildContext context, WidgetRef ref) async {
    final settings = ref.read(appSettingsProvider);
    await settings.setOnboardingComplete(true);
    await settings.setNeedsSignIn(false);
    if (settings.backupEnabled) {
      await CloudBackupService.schedulePeriodicBackup();
    }
    if (!context.mounted) return;
    // Avoid '!_debugLocked' if a prior route transition is still settling.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.mounted) onComplete();
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: cs.secondaryContainer,
            ),
            child: Icon(
              Icons.check_circle_rounded,
              size: 40,
              color: cs.secondary,
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          Text(
            signInOnly ? 'Welcome back!' : "You're all set!",
            style: theme.textTheme.headlineMedium
                ?.copyWith(fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            signInOnly
                ? 'You are signed in again. Your leads and backups are ready.'
                : 'Your leads are ready to capture. Start adding customers and '
                    'tracking your pipeline.',
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: cs.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.xl),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => _finish(context, ref),
              child: Text(signInOnly ? 'Continue' : 'Start Using Kiko'),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Step dots indicator
// ─────────────────────────────────────────────────────────────────────────────

class _StepDots extends StatelessWidget {
  const _StepDots({required this.total, required this.current});

  final int total;
  final int current;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(total, (i) {
        final active = i == current;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          margin: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          width: active ? 24 : 8,
          height: 8,
          decoration: BoxDecoration(
            borderRadius: AppRadii.borderPill,
            color: active ? cs.primary : cs.outlineVariant,
          ),
        );
      }),
    );
  }
}
