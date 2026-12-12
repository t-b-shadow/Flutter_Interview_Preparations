import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'features/attachments/attachment_picker.dart';
import 'features/attachments/attachment_service.dart';
import 'features/attachments/http_resumable_attachment_transport.dart';
import 'features/attachments/resumable_attachment_upload.dart';
import 'features/session/api_auth.dart';
import 'features/session/api_session_shell.dart';
import 'features/session/demo_session.dart';
import 'features/work_orders/application/work_order_sync_coordinator.dart';
import 'features/work_orders/data/http_work_order_sync_transport.dart';
import 'features/work_orders/data/http_work_orders_api.dart';
import 'features/work_orders/data/sqlite_work_orders_repository.dart';
import 'features/work_orders/domain/work_order.dart';

const _apiBaseUrl = String.fromEnvironment('FIELDOPS_API_BASE_URL');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final supportDirectory = await getApplicationSupportDirectory();

  if (_apiBaseUrl.trim().isEmpty) {
    runApp(
      DemoSessionShell(
        initialSession: DemoAccountSession.accounts.first,
        openSession: (session) async {
          final repository = await SqliteWorkOrdersRepository.open(
            accountScopeId: session.accountScopeId,
          );
          try {
            await repository.seedDemoDataIfEmpty(sampleWorkOrders);
            final attachmentService = WorkOrderAttachmentService(
              store: repository,
              storage: PrivateAttachmentStorage(
                applicationSupportDirectory: supportDirectory,
                accountScopeId: session.accountScopeId,
              ),
              picker: ImagePickerAttachmentPicker(),
            );
            await attachmentService.removeOrphanFiles();
            return SessionAppServices(
              repository: repository,
              attachmentService: attachmentService,
              dispose: repository.close,
            );
          } catch (_) {
            await repository.close();
            rethrow;
          }
        },
      ),
    );
    return;
  }

  final api = FieldOpsAuthApi(apiBaseUri: Uri.parse(_apiBaseUrl));
  runApp(
    ApiSessionShell(
      api: api,
      storage: SecureAuthSessionStorage(),
      openSession: (session) async {
        final repository = await SqliteWorkOrdersRepository.open(
          accountScopeId: session.accountScopeId,
        );
        HttpWorkOrderSyncTransport? operationTransport;
        HttpWorkOrdersApi? workOrdersApi;
        HttpResumableAttachmentTransport? attachmentTransport;
        try {
          Future<String?> accessToken() async => session.accessToken;
          final currentOperationTransport = HttpWorkOrderSyncTransport(
            operationsEndpoint: _apiEndpoint(_apiBaseUrl, const [
              'work-order-operations',
            ]),
            accessTokenProvider: accessToken,
          );
          operationTransport = currentOperationTransport;
          final currentWorkOrdersApi = HttpWorkOrdersApi(
            workOrdersEndpoint: _apiEndpoint(_apiBaseUrl, const [
              'work-orders',
            ]),
            accessTokenProvider: accessToken,
          );
          workOrdersApi = currentWorkOrdersApi;
          final currentAttachmentTransport = HttpResumableAttachmentTransport(
            uploadsEndpoint: _apiEndpoint(_apiBaseUrl, const ['uploads']),
            accessTokenProvider: accessToken,
          );
          attachmentTransport = currentAttachmentTransport;
          final attachmentService = WorkOrderAttachmentService(
            store: repository,
            storage: PrivateAttachmentStorage(
              applicationSupportDirectory: supportDirectory,
              accountScopeId: session.accountScopeId,
            ),
            picker: ImagePickerAttachmentPicker(),
          );
          await attachmentService.removeOrphanFiles();
          final syncCoordinator = WorkOrderSyncCoordinator(
            store: repository,
            transport: currentOperationTransport,
          );
          final uploadCoordinator = ResumableAttachmentUploadCoordinator(
            store: repository,
            transport: currentAttachmentTransport,
          );
          return ApiSessionServices(
            repository: repository,
            attachmentService: attachmentService,
            attachmentUploadCoordinator: uploadCoordinator,
            syncCoordinator: syncCoordinator,
            refreshWorkOrders: () async {
              final remote = await currentWorkOrdersApi.fetchWorkOrders();
              await repository.mergeRemoteWorkOrders(remote);
            },
            dispose: () async {
              operationTransport?.close();
              currentWorkOrdersApi.close();
              currentAttachmentTransport.close();
              await repository.close();
            },
          );
        } catch (_) {
          operationTransport?.close(force: true);
          workOrdersApi?.close(force: true);
          attachmentTransport?.close(force: true);
          await repository.close();
          rethrow;
        }
      },
    ),
  );
}

Uri _apiEndpoint(String baseUrl, List<String> endpointSegments) {
  final baseUri = Uri.parse(baseUrl);
  return baseUri.replace(
    pathSegments: [
      ...baseUri.pathSegments.where((segment) => segment.isNotEmpty),
      'v1',
      ...endpointSegments,
    ],
  );
}
