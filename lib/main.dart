import 'dart:async';

import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/ortak_repository.dart';
import 'data/supabase_ortak_repository.dart';
import 'screens/auth_screen.dart';
import 'screens/home_shell.dart';
import 'screens/onboarding_screen.dart';
import 'screens/reset_password_screen.dart';
import 'services/onboarding_controller.dart';
import 'services/supabase_config.dart';
import 'services/theme_controller.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  ErrorWidget.builder = (FlutterErrorDetails details) {
    return Material(
      color: const Color(0xFFFDF2F2),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  size: 48,
                  color: Color(0xFFB3261E),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Beklenmeyen bir hata oluştu',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF601410),
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                SelectableText(
                  details.exceptionAsString(),
                  style: const TextStyle(fontSize: 13, color: Colors.black87),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  };

  try {
    await initializeDateFormatting('tr_TR');
    final themeController = ThemeController();
    await themeController.load();
    final onboardingController = OnboardingController();
    await onboardingController.load();

    OrtakRepository? repository;
    if (SupabaseConfig.isConfigured) {
      await Supabase.initialize(
        url: SupabaseConfig.url,
        publishableKey: SupabaseConfig.anonKey,
      );
      repository = SupabaseOrtakRepository(Supabase.instance.client);
    }

    runApp(
      HarcamaBolusturmeApp(
        repository: repository,
        themeController: themeController,
        onboardingController: onboardingController,
      ),
    );
  } catch (error, stackTrace) {
    runApp(_StartupErrorApp(error: error, stackTrace: stackTrace));
  }
}

class HarcamaBolusturmeApp extends StatefulWidget {
  const HarcamaBolusturmeApp({
    super.key,
    this.repository,
    this.themeController,
    this.onboardingController,
  });

  final OrtakRepository? repository;
  final ThemeController? themeController;
  final OnboardingController? onboardingController;

  @override
  State<HarcamaBolusturmeApp> createState() => _HarcamaBolusturmeAppState();
}

class _HarcamaBolusturmeAppState extends State<HarcamaBolusturmeApp> {
  late final ThemeController _themeController;
  late final OnboardingController _onboardingController;
  late bool _isSignedIn;
  bool _isPasswordRecovery = false;
  StreamSubscription<OrtakAuthStateChange>? _authEventSub;

  @override
  void initState() {
    super.initState();
    _themeController = widget.themeController ?? ThemeController();
    _onboardingController =
        widget.onboardingController ??
        OnboardingController(initialCompleted: true);
    _isSignedIn = widget.repository?.isSignedIn ?? false;
    _subscribeAuthEvents(widget.repository);
  }

  @override
  void didUpdateWidget(covariant HarcamaBolusturmeApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository != widget.repository) {
      _authEventSub?.cancel();
      _isSignedIn = widget.repository?.isSignedIn ?? false;
      _isPasswordRecovery = false;
      _subscribeAuthEvents(widget.repository);
    }
  }

  void _subscribeAuthEvents(OrtakRepository? repo) {
    if (repo == null) return;
    _authEventSub = repo.authEvents().listen((event) {
      if (!mounted) return;
      if (event.event == OrtakAuthEvent.passwordRecovery) {
        setState(() {
          _isPasswordRecovery = true;
          _isSignedIn = repo.isSignedIn;
        });
      } else if (event.event == OrtakAuthEvent.signedOut) {
        setState(() {
          _isPasswordRecovery = false;
          _isSignedIn = false;
        });
      }
    });
  }

  @override
  void dispose() {
    _authEventSub?.cancel();
    super.dispose();
  }

  void _refreshAuthState() {
    setState(() {
      _isSignedIn = widget.repository?.isSignedIn ?? false;
    });
  }

  void _finishPasswordRecovery() {
    setState(() {
      _isPasswordRecovery = false;
      _isSignedIn = widget.repository?.isSignedIn ?? false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final repo = widget.repository;

    return AnimatedBuilder(
      animation: Listenable.merge([_themeController, _onboardingController]),
      builder: (context, _) {
        return MaterialApp(
          title: 'Ortak',
          debugShowCheckedModeBanner: false,
          themeMode: _themeController.themeMode,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          home: repo == null
              ? const _MissingConfigScreen()
              : _onboardingController.shouldShowOnboarding
              ? OnboardingScreen(
                  onCompleted: () {
                    _onboardingController.complete();
                  },
                )
              : _isPasswordRecovery
              ? ResetPasswordScreen(
                  repository: repo,
                  onPasswordUpdated: _finishPasswordRecovery,
                  onCancel: _finishPasswordRecovery,
                )
              : _isSignedIn
              ? HomeShell(
                  repository: repo,
                  themeController: _themeController,
                  onSignedOut: _refreshAuthState,
                )
              : AuthScreen(
                  repository: repo,
                  onAuthenticated: _refreshAuthState,
                ),
        );
      },
    );
  }
}

class _MissingConfigScreen extends StatelessWidget {
  const _MissingConfigScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ortak')),
      body: const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Supabase yapılandırması bulunamadı.\n'
            'Lütfen uygulamayı --dart-define-from-file=dart_defines.json '
            'parametresiyle çalıştırın.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}

class _StartupErrorApp extends StatelessWidget {
  const _StartupErrorApp({required this.error, required this.stackTrace});

  final Object error;
  final StackTrace stackTrace;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ortak',
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  size: 48,
                  color: Color(0xFFB3261E),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Uygulama başlatılırken hata oluştu',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                SelectableText(error.toString()),
                const SizedBox(height: 12),
                SelectableText(
                  stackTrace.toString(),
                  style: const TextStyle(fontSize: 11, color: Colors.black54),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
