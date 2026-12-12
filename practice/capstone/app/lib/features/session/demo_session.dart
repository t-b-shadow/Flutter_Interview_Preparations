import 'dart:async';

import 'package:flutter/material.dart';

import '../../app.dart';
import '../attachments/attachment_service.dart';
import '../attachments/resumable_attachment_upload.dart';
import '../work_orders/application/work_order_sync_coordinator.dart';
import '../work_orders/domain/work_orders_repository.dart';

class DemoAccountSession {
  const DemoAccountSession({
    required this.accountScopeId,
    required this.displayName,
  });

  final String accountScopeId;
  final String displayName;

  static const accounts = <DemoAccountSession>[
    DemoAccountSession(
      accountScopeId: 'demo-account-a',
      displayName: 'Demo technician A',
    ),
    DemoAccountSession(
      accountScopeId: 'demo-account-b',
      displayName: 'Demo technician B',
    ),
  ];
}

class SessionAppServices {
  const SessionAppServices({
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

typedef SessionServicesFactory = Future<SessionAppServices> Function(
  DemoAccountSession session,
);

/// Demo-only account boundary. It is deliberately not an identity provider.
class DemoSessionShell extends StatefulWidget {
  const DemoSessionShell({
    required this.openSession,
    this.initialSession,
    super.key,
  });

  final SessionServicesFactory openSession;
  final DemoAccountSession? initialSession;

  @override
  State<DemoSessionShell> createState() => _DemoSessionShellState();
}

class _DemoSessionShellState extends State<DemoSessionShell> {
  DemoAccountSession? _session;
  SessionAppServices? _services;
  Object? _openError;
  bool _isOpening = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _activate(widget.initialSession);
  }

  Future<void> _activate(DemoAccountSession? session) async {
    final generation = ++_generation;
    final previousServices = _services;
    setState(() {
      _session = session;
      _services = null;
      _openError = null;
      _isOpening = session != null;
    });

    if (previousServices != null) {
      await WidgetsBinding.instance.endOfFrame;
      await previousServices.dispose();
    }
    if (session == null || !mounted || generation != _generation) return;

    try {
      final services = await widget.openSession(session);
      if (!mounted || generation != _generation) {
        await services.dispose();
        return;
      }
      setState(() {
        _services = services;
        _isOpening = false;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _openError = error;
        _isOpening = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final services = _services;
    final session = _session;
    if (_isOpening) {
      return const MaterialApp(
        home: Scaffold(
          body: Center(
            child: CircularProgressIndicator(
              semanticsLabel: 'Opening account data',
            ),
          ),
        ),
      );
    }
    if (_openError != null) {
      return MaterialApp(
        home: Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Could not open this demo account.'),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => unawaited(_activate(session)),
                  child: const Text('Try again'),
                ),
                TextButton(
                  onPressed: () => unawaited(_activate(null)),
                  child: const Text('Choose another account'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (services != null && session != null) {
      return FieldOpsApp(
        repository: services.repository,
        attachmentService: services.attachmentService,
        attachmentUploadCoordinator: services.attachmentUploadCoordinator,
        syncCoordinator: services.syncCoordinator,
        refreshWorkOrders: services.refreshWorkOrders,
        accountLabel: session.displayName,
        onSignOut: () => unawaited(_activate(null)),
        signOutLabel: 'Switch demo account / sign out',
      );
    }

    return MaterialApp(
      title: 'FieldOps demo accounts',
      home: Scaffold(
        appBar: AppBar(title: const Text('FieldOps demo')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                'Choose a demo account',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text(
                'This selection demonstrates account isolation. It does not '
                'authenticate with a service.',
              ),
              const SizedBox(height: 16),
              for (final account in DemoAccountSession.accounts)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: OutlinedButton.icon(
                    onPressed: () => unawaited(_activate(account)),
                    icon: const Icon(Icons.person_outline),
                    label: Text(account.displayName),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
