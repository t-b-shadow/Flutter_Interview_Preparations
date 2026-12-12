import 'package:flutter/material.dart';

import 'features/attachments/attachment_service.dart';
import 'features/attachments/resumable_attachment_upload.dart';
import 'features/work_orders/application/work_order_sync_coordinator.dart';
import 'features/work_orders/domain/work_orders_repository.dart';
import 'features/work_orders/presentation/work_orders_screen.dart';
import 'navigation/work_order_deep_link.dart';

class AppLifecyclePrivacyShield extends StatefulWidget {
  const AppLifecyclePrivacyShield({required this.child, super.key});

  final Widget child;

  @override
  State<AppLifecyclePrivacyShield> createState() =>
      _AppLifecyclePrivacyShieldState();
}

class _AppLifecyclePrivacyShieldState extends State<AppLifecyclePrivacyShield>
    with WidgetsBindingObserver {
  late bool _isObscured;

  @override
  void initState() {
    super.initState();
    final state = WidgetsBinding.instance.lifecycleState;
    _isObscured = state != null && state != AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final shouldObscure = state != AppLifecycleState.resumed;
    if (_isObscured == shouldObscure) return;
    setState(() => _isObscured = shouldObscure);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      if (_isObscured) ExcludeSemantics(child: widget.child) else widget.child,
      if (_isObscured)
        ColoredBox(
          color: Colors.black,
          child: Center(
            child: Semantics(
              liveRegion: true,
              label: 'App content hidden while the app is inactive.',
              child: const Text(
                'FieldOps is inactive',
                style: TextStyle(color: Colors.white, fontSize: 18),
              ),
            ),
          ),
        ),
    ],
  );
}

class FieldOpsApp extends StatelessWidget {
  const FieldOpsApp({
    required this.repository,
    this.syncCoordinator,
    this.attachmentService,
    this.attachmentUploadCoordinator,
    this.refreshWorkOrders,
    this.accountLabel,
    this.onSignOut,
    this.signOutLabel = 'Switch demo account / sign out',
    this.initialRoute,
    super.key,
  });

  final WorkOrdersRepository repository;
  final WorkOrderSyncCoordinator? syncCoordinator;
  final WorkOrderAttachmentService? attachmentService;
  final ResumableAttachmentUploadCoordinator? attachmentUploadCoordinator;
  final Future<void> Function()? refreshWorkOrders;
  final String? accountLabel;
  final VoidCallback? onSignOut;
  final String signOutLabel;
  final String? initialRoute;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FieldOps',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF176B5B)),
        useMaterial3: true,
      ),
      builder: (context, child) =>
          AppLifecyclePrivacyShield(child: child ?? const SizedBox.shrink()),
      initialRoute: initialRoute ?? '/',
      onGenerateRoute: (settings) {
        final routeName = settings.name ?? '/';
        final link = WorkOrderDeepLink.parseInitialRoute(routeName);
        final Widget destination = link == null
            ? WorkOrdersScreen(
                repository: repository,
                syncCoordinator: syncCoordinator,
                attachmentService: attachmentService,
                attachmentUploadCoordinator: attachmentUploadCoordinator,
                refreshWorkOrders: refreshWorkOrders,
                accountLabel: accountLabel,
                onSignOut: onSignOut,
                signOutLabel: signOutLabel,
              )
            : WorkOrderDeepLinkTarget(
                workOrderId: link.workOrderId,
                repository: repository,
                attachmentService: attachmentService,
                attachmentUploadCoordinator: attachmentUploadCoordinator,
              );
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => destination,
        );
      },
      onGenerateInitialRoutes: (routeName) {
        final link = WorkOrderDeepLink.parseInitialRoute(routeName);
        final Widget destination = link == null
            ? WorkOrdersScreen(
                repository: repository,
                syncCoordinator: syncCoordinator,
                attachmentService: attachmentService,
                attachmentUploadCoordinator: attachmentUploadCoordinator,
                refreshWorkOrders: refreshWorkOrders,
                accountLabel: accountLabel,
                onSignOut: onSignOut,
                signOutLabel: signOutLabel,
              )
            : WorkOrderDeepLinkTarget(
                workOrderId: link.workOrderId,
                repository: repository,
                attachmentService: attachmentService,
                attachmentUploadCoordinator: attachmentUploadCoordinator,
              );
        return [
          MaterialPageRoute<void>(
            settings: RouteSettings(name: routeName),
            builder: (_) => destination,
          ),
        ];
      },
    );
  }
}
