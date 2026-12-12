import 'dart:async';

import 'package:flutter/material.dart';

import '../../app.dart';
import '../attachments/attachment_service.dart';
import '../attachments/resumable_attachment_upload.dart';
import '../work_orders/application/work_order_sync_coordinator.dart';
import '../work_orders/domain/work_orders_repository.dart';
import 'api_auth.dart';

class ApiSessionServices {
  const ApiSessionServices({
    required this.repository,
    required this.dispose,
    this.attachmentService,
    this.attachmentUploadCoordinator,
    this.syncCoordinator,
    this.refreshWorkOrders,
  });

  final WorkOrdersRepository repository;
  final WorkOrderAttachmentService? attachmentService;
  final ResumableAttachmentUploadCoordinator? attachmentUploadCoordinator;
  final WorkOrderSyncCoordinator? syncCoordinator;
  final Future<void> Function()? refreshWorkOrders;
  final Future<void> Function() dispose;
}

typedef ApiSessionServicesFactory = Future<ApiSessionServices> Function(
  AuthenticatedSession session,
);

class ApiSessionShell extends StatefulWidget {
  const ApiSessionShell({
    required this.api,
    required this.storage,
    required this.openSession,
    super.key,
  });

  final FieldOpsAuthApi api;
  final AuthSessionStorage storage;
  final ApiSessionServicesFactory openSession;

  @override
  State<ApiSessionShell> createState() => _ApiSessionShellState();
}

class _ApiSessionShellState extends State<ApiSessionShell> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  AuthenticatedSession? _session;
  ApiSessionServices? _services;
  String? _errorMessage;
  bool _isLoading = true;
  bool _isSigningIn = false;
  bool _isSigningOut = false;
  bool _canRetryRestore = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_restoreSession());
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    unawaited(_services?.dispose());
    widget.api.close();
    super.dispose();
  }

  Future<void> _restoreSession() async {
    final generation = ++_generation;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final stored = await widget.storage.read();
      if (stored == null) {
        _showLogin();
        return;
      }
      if (stored.isExpiredAt(DateTime.now())) {
        await widget.storage.clear();
        _showLogin();
        return;
      }
      final AuthenticatedSession validated;
      try {
        validated = await widget.api.validateSession(stored.accessToken);
      } on AuthApiException catch (error) {
        if (error.isInvalidSession) {
          await widget.storage.clear();
          _showLogin();
        } else {
          // Preserve access to the unexpired local account cache during an outage.
          await _openSession(stored, generation: generation);
        }
        return;
      }
      if (validated.isExpiredAt(DateTime.now())) {
        await widget.storage.clear();
        _showLogin();
        return;
      }
      await widget.storage.write(validated);
      await _openSession(validated, generation: generation);
    } on AuthApiException catch (error) {
      if (error.isInvalidSession) {
        await widget.storage.clear();
        _showLogin();
      } else {
        _showStartupError();
      }
    } catch (_) {
      _showStartupError();
    }
  }

  void _showLogin() {
    if (!mounted) return;
    setState(() {
      _session = null;
      _services = null;
      _errorMessage = null;
      _canRetryRestore = false;
      _isLoading = false;
    });
  }

  void _showStartupError() {
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _canRetryRestore = true;
      _errorMessage = 'Could not validate the saved session. Check your connection and retry.';
    });
  }

  Future<void> _submitLogin() async {
    if (_isSigningIn) return;
    final username = _usernameController.text.trim();
    final password = _passwordController.text;
    if (username.isEmpty || password.isEmpty) {
      setState(() => _errorMessage = 'Enter your username and password.');
      return;
    }
    setState(() {
      _isSigningIn = true;
      _errorMessage = null;
    });
    AuthenticatedSession? issuedSession;
    try {
      final session = await widget.api.login(
        username: username,
        password: password,
      );
      issuedSession = session;
      if (session.isExpiredAt(DateTime.now())) {
        throw const AuthApiException(
          'The login response contained an expired session.',
        );
      }
      await widget.storage.write(session);
      _passwordController.clear();
      await _openSession(session, generation: _generation);
    } on AuthApiException {
      await _revokeFailedLogin(issuedSession);
      if (mounted) {
        setState(
          () => _errorMessage =
              'Sign in failed. Check your credentials or connection.',
        );
      }
    } catch (_) {
      await _revokeFailedLogin(issuedSession);
      if (mounted) {
        setState(
          () => _errorMessage =
              'Could not open your account data. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _isSigningIn = false);
    }
  }

  Future<void> _revokeFailedLogin(AuthenticatedSession? session) async {
    if (session != null) {
      try {
        await widget.api.logout(session.accessToken);
      } catch (_) {
        // Clear local credentials even if revocation cannot reach the server.
      }
    }
    await widget.storage.clear();
  }

  Future<void> _openSession(
    AuthenticatedSession session, {
    required int generation,
  }) async {
    final services = await widget.openSession(session);
    if (!mounted || generation != _generation) {
      await services.dispose();
      return;
    }
    setState(() {
      _session = session;
      _services = services;
      _errorMessage = null;
      _canRetryRestore = false;
      _isLoading = false;
    });
  }

  Future<void> _signOut() async {
    if (_isSigningOut) return;
    final session = _session;
    final services = _services;
    final generation = ++_generation;
    setState(() {
      _isSigningOut = true;
      _services = null;
      _isLoading = true;
    });
    try {
      await services?.dispose();
    } catch (_) {
      // Local credentials are cleared even if a client fails to dispose.
    }
    var logoutFailed = false;
    if (session != null) {
      try {
        await widget.api.logout(session.accessToken);
      } catch (_) {
        logoutFailed = true;
      }
    }
    await widget.storage.clear();
    if (!mounted || generation != _generation) return;
    setState(() {
      _session = null;
      _isLoading = false;
      _isSigningOut = false;
      _canRetryRestore = false;
      _errorMessage = logoutFailed
          ? 'Signed out locally. The server could not be reached to revoke this session.'
          : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const MaterialApp(
        home: Scaffold(
          body: Center(
            child: CircularProgressIndicator(
              semanticsLabel: 'Validating session',
            ),
          ),
        ),
      );
    }

    final session = _session;
    final services = _services;
    if (session != null && services != null) {
      return FieldOpsApp(
        repository: services.repository,
        attachmentService: services.attachmentService,
        attachmentUploadCoordinator: services.attachmentUploadCoordinator,
        syncCoordinator: services.syncCoordinator,
        refreshWorkOrders: services.refreshWorkOrders,
        accountLabel: session.displayName,
        onSignOut: () => unawaited(_signOut()),
        signOutLabel: 'Sign out',
      );
    }

    return MaterialApp(
      title: 'FieldOps sign in',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF176B5B)),
        useMaterial3: true,
      ),
      home: Scaffold(
        appBar: AppBar(title: const Text('FieldOps sign in')),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Sign in',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: _usernameController,
                      enabled: !_isSigningIn,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.username],
                      decoration: const InputDecoration(
                        labelText: 'Username',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _passwordController,
                      enabled: !_isSigningIn,
                      obscureText: true,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.password],
                      onSubmitted: (_) => unawaited(_submitLogin()),
                      decoration: const InputDecoration(
                        labelText: 'Password',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    if (_errorMessage != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _errorMessage!,
                        key: const ValueKey('auth-error'),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                      if (_canRetryRestore) ...[
                        const SizedBox(height: 8),
                        OutlinedButton(
                          onPressed: _isLoading ? null : _restoreSession,
                          child: const Text('Retry session validation'),
                        ),
                      ],
                    ],
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _isSigningIn ? null : _submitLogin,
                      child: _isSigningIn
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Sign in'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
