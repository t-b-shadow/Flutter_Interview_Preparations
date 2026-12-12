# FieldOps local Go/PostgreSQL backend

This local learning backend provides PostgreSQL-backed work-order and operation APIs, database-backed local username/password sessions, and resumable attachment uploads. The Flutter app remains offline by default; setting `FIELDOPS_API_BASE_URL` enables sign-in, authenticated cache refresh, sync, and upload.

This is **not a production identity or deployment setup**. Do not use real customer data, expose the API to a network, or treat local filesystem upload storage as production object storage.

## Create the local database

Requirements: PostgreSQL running on `127.0.0.1:5432`, Go installed, and the PostgreSQL admin password available locally. On Windows, run from this directory:

```powershell
.\setup-local.ps1
```

The script prompts for the PostgreSQL admin password without echoing it, creates or updates the `fieldops_app` role using a newly generated random password, creates the `fieldops` database, and writes two generated local username/password pairs to `.env.local`. It does not write the admin password into the project. If `psql.exe` is not at `C:\Program Files\PostgreSQL\19\bin\psql.exe`, set `FIELDOPS_PSQL_PATH` before running the script.

The generated `.env.local` and `data/uploads/` are ignored by Git. Never commit these credentials or upload data. Passwords are bcrypt-hashed before the API stores them; plaintext credentials exist only in the local environment file/process environment. Startup provisions or updates the users with fixed scopes `demo-account-a` and `demo-account-b`.

## Run the API

```powershell
go mod tidy
go run ./cmd/api
```

On startup, the API connects to PostgreSQL, applies ordered SQL migrations transactionally, inserts synthetic work-order/checklist seed data, and bcrypt-hashes the two configured local users. It listens only on `127.0.0.1:8080` by default. `FIELDOPS_UPLOAD_DIR` defaults to `data/uploads` relative to the backend working directory.

Check database health:

```powershell
Invoke-RestMethod http://127.0.0.1:8080/healthz
```

### Authentication

- `POST /v1/auth/login` — JSON `{ "username": "...", "password": "..." }`; returns `accessToken`, `accountScopeId`, `displayName`, and `expiresAt`.
- `GET /v1/auth/session` — validates the current bearer session and returns the identity fields without the token.
- `POST /v1/auth/logout` — revokes the current session.

Opaque random bearer tokens are stored only as SHA-256 hashes in `auth_sessions`, expire after 24 hours, and are checked against PostgreSQL on every authenticated request. Logout revokes that session. Credentials are local demo accounts, not a replacement for a production identity provider.

### Work orders and uploads

- `GET /v1/work-orders` — returns the authenticated account's work orders and checklist definitions.
- `POST /v1/work-order-operations` — accepts `save_note` and `set_checklist_item` operations with an `Idempotency-Key` equal to `operationId`.
- `POST /v1/uploads` — creates or resumes a session using JSON `attachmentId`, `workOrderId`, `contentType`, and `sizeBytes`; the `Idempotency-Key` must equal `attachmentId`.
- `GET /v1/uploads/{uploadId}/status` — returns the committed byte offset.
- `PUT /v1/uploads/{uploadId}` — appends a chunk using `Content-Range: bytes start-end/total` and `application/octet-stream`.
- `POST /v1/uploads/{uploadId}/complete` — verifies the full byte count and file signature, computes/stores SHA-256, and returns a stable `remoteAttachmentId` on replay.

Uploads are restricted to the authenticated account's existing work orders, image/jpeg, image/png, image/webp, or image/heic content types, and 10 MiB maximum. Database row locks serialize writes per upload. Chunk contents are atomically replaced on disk before the matching offset commits; retries of an already committed identical chunk are safe. Upload metadata and completion hashes are in PostgreSQL; blob/session files live under the configured upload directory. This local disk arrangement has no object-store guarantees, replication, lifecycle management, or backup policy and is not production object-storage readiness.

## Validate

```powershell
gofmt -w ./cmd ./internal
go test ./...
go vet ./...
```

The PostgreSQL integration test runs when `FIELDOPS_DATABASE_URL` is available in the process environment or `.env.local`; otherwise it is skipped. It covers login, tenant scope, session revocation, upload resume/replay, invalid offsets, and completion. The backend applies request-size bounds, parameterized SQL, DB-derived account scoping, and security headers, but does not include production TLS, rate limiting, identity-provider integration, upload malware scanning, migration rollback tooling, backup/retention policy, or production observability.
