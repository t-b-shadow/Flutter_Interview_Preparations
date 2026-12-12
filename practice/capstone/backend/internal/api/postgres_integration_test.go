package api

import (
	"bytes"
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"fieldops/backend/internal/database"

	"github.com/jackc/pgx/v5/pgxpool"
)

func TestPostgresAPIIntegration(t *testing.T) {
	values, _ := readLocalEnv(filepath.Join("..", "..", ".env.local"))
	databaseURL := strings.TrimSpace(os.Getenv("FIELDOPS_DATABASE_URL"))
	if databaseURL == "" {
		databaseURL = values["FIELDOPS_DATABASE_URL"]
	}
	if databaseURL == "" {
		t.Skip("FIELDOPS_DATABASE_URL is not configured")
	}

	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()
	pool, err := database.Open(ctx, databaseURL)
	if err != nil {
		t.Fatalf("open test database: %v", err)
	}
	t.Cleanup(pool.Close)

	randomID := make([]byte, 8)
	if _, err := rand.Read(randomID); err != nil {
		t.Fatal(err)
	}
	suffix := hex.EncodeToString(randomID)
	scope := "integration-" + suffix
	otherScope := scope + "-other"
	const workOrderID = "WO-TEST-1"
	const itemID = "check-1"
	usernameA, usernameB := "test-a-"+suffix, "test-b-"+suffix
	passwordA, passwordB := "test-password-A-"+suffix, "test-password-B-"+suffix
	if err := ProvisionLocalUsers(ctx, pool, []LocalUser{
		{Username: usernameA, Password: passwordA, AccountScope: scope, DisplayName: "Integration A"},
		{Username: usernameB, Password: passwordB, AccountScope: otherScope, DisplayName: "Integration B"},
	}); err != nil {
		t.Fatalf("provision integration users: %v", err)
	}
	t.Cleanup(func() {
		cleanupCtx, cleanupCancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cleanupCancel()
		_, _ = pool.Exec(cleanupCtx, `DELETE FROM idempotency_records WHERE account_scope_id = $1`, scope)
		_, _ = pool.Exec(cleanupCtx, `DELETE FROM work_orders WHERE account_scope_id IN ($1, $2)`, scope, otherScope)
		_, _ = pool.Exec(cleanupCtx, `DELETE FROM users WHERE username IN ($1, $2)`, usernameA, usernameB)
	})
	handler := NewWithUploadDir(pool, t.TempDir()).Handler()
	health := httptest.NewRecorder()
	handler.ServeHTTP(health, httptest.NewRequest(http.MethodGet, "/healthz", nil))
	if health.Code != http.StatusOK {
		t.Fatalf("database health status = %d, body = %s", health.Code, health.Body.String())
	}
	tokenA := loginToken(t, handler, usernameA, passwordA, scope, "Integration A")
	tokenB := loginToken(t, handler, usernameB, passwordB, otherScope, "Integration B")
	var passwordHash string
	if err := pool.QueryRow(ctx, `SELECT password_hash FROM users WHERE username = $1`, usernameA).Scan(&passwordHash); err != nil ||
		passwordHash == passwordA || !strings.HasPrefix(passwordHash, "$2") {
		t.Fatalf("password was not stored as a bcrypt hash: hash=%q err=%v", passwordHash, err)
	}
	tokenHash := sha256.Sum256([]byte(tokenA))
	var storedTokenHash []byte
	if err := pool.QueryRow(ctx, `SELECT token_hash FROM auth_sessions WHERE token_hash = $1`, tokenHash[:]).Scan(&storedTokenHash); err != nil ||
		bytes.Equal(storedTokenHash, []byte(tokenA)) {
		t.Fatalf("session token was not stored as a SHA-256 hash: err=%v", err)
	}
	badLoginBody, _ := json.Marshal(map[string]string{"username": usernameA, "password": "incorrect-password"})
	badLogin := authorizedRequest(handler, http.MethodPost, "/v1/auth/login", "", badLoginBody, nil)
	if badLogin.Code != http.StatusUnauthorized {
		t.Fatalf("invalid password login status=%d, want 401", badLogin.Code)
	}

	if _, err := pool.Exec(ctx, `
		INSERT INTO work_orders (account_scope_id, id, title, site, status)
		VALUES ($1, $2, 'Integration work order', 'Test site', 'assigned'),
		       ($3, $2, 'Other tenant order', 'Other site', 'assigned')`, scope, workOrderID, otherScope); err != nil {
		t.Fatalf("insert test work order: %v", err)
	}
	if _, err := pool.Exec(ctx, `
		INSERT INTO checklist_items (account_scope_id, work_order_id, id, label)
		VALUES ($1, $2, $3, 'Confirm test fixture')`, scope, workOrderID, itemID); err != nil {
		t.Fatalf("insert test checklist item: %v", err)
	}

	requestBody := fmt.Appendf(nil, `{"operationId":"%s","workOrderId":"%s","operationType":"save_note","payload":{"note":"persisted once"}}`, "operation-1", workOrderID)

	first := postOperation(t, handler, tokenA, "operation-1", requestBody)
	if first.Code != http.StatusOK {
		t.Fatalf("first operation status = %d, body = %s", first.Code, first.Body.String())
	}
	var firstResponse operationResponse
	if err := json.Unmarshal(first.Body.Bytes(), &firstResponse); err != nil {
		t.Fatal(err)
	}
	if firstResponse.Outcome != "accepted" || firstResponse.OperationID != "operation-1" {
		t.Fatalf("unexpected first operation response: %+v", firstResponse)
	}

	replay := postOperation(t, handler, tokenA, "operation-1", requestBody)
	if replay.Code != http.StatusOK || replay.Body.String() != first.Body.String() {
		t.Fatalf("replay did not return the stored response: status=%d body=%s", replay.Code, replay.Body.String())
	}

	conflictingReplay := postOperation(t, handler, tokenA, "operation-1", fmt.Appendf(
		nil,
		`{"operationId":"operation-1","workOrderId":"%s","operationType":"save_note","payload":{"note":"different"}}`,
		workOrderID,
	))
	if conflictingReplay.Code != http.StatusConflict {
		t.Fatalf("reused key with a different body status = %d, want 409", conflictingReplay.Code)
	}

	var storedNote string
	if err := pool.QueryRow(ctx, `
		SELECT note FROM work_order_notes WHERE account_scope_id = $1 AND work_order_id = $2`,
		scope, workOrderID,
	).Scan(&storedNote); err != nil {
		t.Fatalf("read persisted note: %v", err)
	}
	if storedNote != "persisted once" {
		t.Fatalf("stored note = %q, want original operation payload", storedNote)
	}

	checklistBody := fmt.Appendf(
		nil,
		`{"operationId":"operation-2","workOrderId":"%s","operationType":"set_checklist_item","payload":{"itemId":"%s","isComplete":true}}`,
		workOrderID,
		itemID,
	)
	checklistResponse := postOperation(t, handler, tokenA, "operation-2", checklistBody)
	if checklistResponse.Code != http.StatusOK {
		t.Fatalf("checklist operation status = %d, body = %s", checklistResponse.Code, checklistResponse.Body.String())
	}
	var isComplete bool
	if err := pool.QueryRow(ctx, `
		SELECT is_complete FROM checklist_answers
		WHERE account_scope_id = $1 AND work_order_id = $2 AND checklist_item_id = $3`,
		scope, workOrderID, itemID,
	).Scan(&isComplete); err != nil {
		t.Fatalf("read persisted checklist answer: %v", err)
	}
	if !isComplete {
		t.Fatal("checklist answer was not persisted")
	}

	otherAccount := httptest.NewRecorder()
	request := httptest.NewRequest(http.MethodGet, "/v1/work-orders", nil)
	request.Header.Set("Authorization", "Bearer "+tokenB)
	handler.ServeHTTP(otherAccount, request)
	var otherOrders []workOrder
	if otherAccount.Code != http.StatusOK || json.Unmarshal(otherAccount.Body.Bytes(), &otherOrders) != nil ||
		len(otherOrders) != 1 || otherOrders[0].Title != "Other tenant order" {
		t.Fatalf("other account received incorrect scoped data: status=%d body=%s", otherAccount.Code, otherAccount.Body.String())
	}

	testUploadLifecycle(t, pool, handler, tokenA, tokenB, workOrderID)

	session := authorizedRequest(handler, http.MethodGet, "/v1/auth/session", tokenA, nil, nil)
	if session.Code != http.StatusOK || !strings.Contains(session.Body.String(), `"accountScopeId":"`+scope+`"`) ||
		strings.Contains(session.Body.String(), `"accessToken"`) {
		t.Fatalf("session identity response invalid: status=%d body=%s", session.Code, session.Body.String())
	}
	logout := authorizedRequest(handler, http.MethodPost, "/v1/auth/logout", tokenA, nil, nil)
	if logout.Code != http.StatusNoContent {
		t.Fatalf("logout status = %d, body=%s", logout.Code, logout.Body.String())
	}
	revoked := authorizedRequest(handler, http.MethodGet, "/v1/auth/session", tokenA, nil, nil)
	if revoked.Code != http.StatusUnauthorized {
		t.Fatalf("revoked session status = %d, want 401", revoked.Code)
	}

	rotationToken := loginToken(t, handler, usernameA, passwordA, scope, "Integration A")
	if err := ProvisionLocalUsers(ctx, pool, []LocalUser{
		{Username: usernameA, Password: passwordA + "-rotated", AccountScope: scope, DisplayName: "Integration A"},
	}); err != nil {
		t.Fatalf("rotate integration credentials: %v", err)
	}
	rotatedSession := authorizedRequest(handler, http.MethodGet, "/v1/auth/session", rotationToken, nil, nil)
	if rotatedSession.Code != http.StatusUnauthorized {
		t.Fatalf("old session after password rotation status = %d, want 401", rotatedSession.Code)
	}
	_ = loginToken(t, handler, usernameA, passwordA+"-rotated", scope, "Integration A")
}

func loginToken(t *testing.T, handler http.Handler, username, password, scope, displayName string) string {
	t.Helper()
	body, _ := json.Marshal(map[string]string{"username": username, "password": password})
	response := httptest.NewRecorder()
	handler.ServeHTTP(response, httptest.NewRequest(http.MethodPost, "/v1/auth/login", bytes.NewReader(body)))
	if response.Code != http.StatusOK {
		t.Fatalf("login status = %d, body=%s", response.Code, response.Body.String())
	}
	var value struct {
		AccessToken    string    `json:"accessToken"`
		AccountScopeID string    `json:"accountScopeId"`
		DisplayName    string    `json:"displayName"`
		ExpiresAt      time.Time `json:"expiresAt"`
	}
	if err := json.Unmarshal(response.Body.Bytes(), &value); err != nil {
		t.Fatal(err)
	}
	if value.AccessToken == "" || value.AccountScopeID != scope || value.DisplayName != displayName || value.ExpiresAt.Before(time.Now()) {
		t.Fatalf("invalid login identity: %+v", value)
	}
	return value.AccessToken
}

func testUploadLifecycle(t *testing.T, pool *pgxpool.Pool, handler http.Handler, tokenA, tokenB, workOrderID string) {
	t.Helper()
	content := []byte{0x89, 'P', 'N', 'G', 0x0d, 0x0a, 0x1a, 0x0a}
	metadata, _ := json.Marshal(uploadRequest{
		AttachmentID: "attachment-integration-1",
		WorkOrderID:  workOrderID,
		ContentType:  "image/png",
		SizeBytes:    int64(len(content)),
	})
	headers := map[string]string{"Idempotency-Key": "attachment-integration-1"}
	created := authorizedRequest(handler, http.MethodPost, "/v1/uploads", tokenA, metadata, headers)
	if created.Code != http.StatusOK {
		t.Fatalf("create upload status=%d body=%s", created.Code, created.Body.String())
	}
	var session struct {
		UploadID string `json:"uploadId"`
		Offset   int64  `json:"offset"`
	}
	if err := json.Unmarshal(created.Body.Bytes(), &session); err != nil || session.UploadID == "" || session.Offset != 0 {
		t.Fatalf("invalid upload response: %s (%v)", created.Body.String(), err)
	}

	foreign := authorizedRequest(handler, http.MethodGet, "/v1/uploads/"+session.UploadID+"/status", tokenB, nil, nil)
	if foreign.Code != http.StatusNotFound {
		t.Fatalf("cross-tenant upload status=%d, want 404", foreign.Code)
	}
	invalidRange := authorizedRequest(handler, http.MethodPut, "/v1/uploads/"+session.UploadID, tokenA, content[:2], map[string]string{
		"Content-Type": "application/octet-stream", "Content-Range": "bytes 1-2/8",
	})
	if invalidRange.Code != http.StatusConflict {
		t.Fatalf("out-of-order upload range status=%d, want 409", invalidRange.Code)
	}

	firstChunk := authorizedRequest(handler, http.MethodPut, "/v1/uploads/"+session.UploadID, tokenA, content[:4], map[string]string{
		"Content-Type": "application/octet-stream", "Content-Range": "bytes 0-3/8",
	})
	if firstChunk.Code != http.StatusOK || !strings.Contains(firstChunk.Body.String(), `"nextOffset":4`) {
		t.Fatalf("first chunk failed: status=%d body=%s", firstChunk.Code, firstChunk.Body.String())
	}
	replayChunk := authorizedRequest(handler, http.MethodPut, "/v1/uploads/"+session.UploadID, tokenA, content[:4], map[string]string{
		"Content-Type": "application/octet-stream", "Content-Range": "bytes 0-3/8",
	})
	if replayChunk.Code != http.StatusOK || !strings.Contains(replayChunk.Body.String(), `"nextOffset":4`) {
		t.Fatalf("identical chunk replay failed: status=%d body=%s", replayChunk.Code, replayChunk.Body.String())
	}
	replayedCreate := authorizedRequest(handler, http.MethodPost, "/v1/uploads", tokenA, metadata, headers)
	var resumed struct {
		UploadID string `json:"uploadId"`
		Offset   int64  `json:"offset"`
	}
	if replayedCreate.Code != http.StatusOK || json.Unmarshal(replayedCreate.Body.Bytes(), &resumed) != nil ||
		resumed.UploadID != session.UploadID || resumed.Offset != 4 {
		t.Fatalf("create did not resume existing upload: status=%d body=%s", replayedCreate.Code, replayedCreate.Body.String())
	}
	incomplete := authorizedRequest(handler, http.MethodPost, "/v1/uploads/"+session.UploadID+"/complete", tokenA, nil, nil)
	if incomplete.Code != http.StatusConflict {
		t.Fatalf("incomplete upload completion status=%d, want 409", incomplete.Code)
	}
	secondChunk := authorizedRequest(handler, http.MethodPut, "/v1/uploads/"+session.UploadID, tokenA, content[4:], map[string]string{
		"Content-Type": "application/octet-stream", "Content-Range": "bytes 4-7/8",
	})
	if secondChunk.Code != http.StatusOK || !strings.Contains(secondChunk.Body.String(), `"nextOffset":8`) {
		t.Fatalf("second chunk failed: status=%d body=%s", secondChunk.Code, secondChunk.Body.String())
	}
	completed := authorizedRequest(handler, http.MethodPost, "/v1/uploads/"+session.UploadID+"/complete", tokenA, nil, nil)
	if completed.Code != http.StatusOK {
		t.Fatalf("upload completion failed: status=%d body=%s", completed.Code, completed.Body.String())
	}
	var remote struct {
		ID string `json:"remoteAttachmentId"`
	}
	if err := json.Unmarshal(completed.Body.Bytes(), &remote); err != nil || remote.ID == "" {
		t.Fatalf("invalid completion response: %s (%v)", completed.Body.String(), err)
	}
	completionReplay := authorizedRequest(handler, http.MethodPost, "/v1/uploads/"+session.UploadID+"/complete", tokenA, nil, nil)
	if completionReplay.Code != http.StatusOK || completionReplay.Body.String() != completed.Body.String() {
		t.Fatalf("completion replay differs: status=%d body=%s", completionReplay.Code, completionReplay.Body.String())
	}
	var hashLength int
	if err := pool.QueryRow(context.Background(), `SELECT octet_length(content_sha256) FROM uploads WHERE upload_id = $1`, session.UploadID).Scan(&hashLength); err != nil || hashLength != 32 {
		t.Fatalf("stored upload digest length=%d err=%v", hashLength, err)
	}

	badContent := []byte("not-png!")
	badMetadata, _ := json.Marshal(uploadRequest{
		AttachmentID: "attachment-invalid-signature",
		WorkOrderID:  workOrderID,
		ContentType:  "image/png",
		SizeBytes:    int64(len(badContent)),
	})
	badCreate := authorizedRequest(handler, http.MethodPost, "/v1/uploads", tokenA, badMetadata,
		map[string]string{"Idempotency-Key": "attachment-invalid-signature"})
	var badSession struct {
		UploadID string `json:"uploadId"`
	}
	if badCreate.Code != http.StatusOK || json.Unmarshal(badCreate.Body.Bytes(), &badSession) != nil {
		t.Fatalf("create invalid-signature test upload: status=%d body=%s", badCreate.Code, badCreate.Body.String())
	}
	badChunk := authorizedRequest(handler, http.MethodPut, "/v1/uploads/"+badSession.UploadID, tokenA, badContent, map[string]string{
		"Content-Type": "application/octet-stream", "Content-Range": "bytes 0-7/8",
	})
	if badChunk.Code != http.StatusOK {
		t.Fatalf("upload invalid-signature test chunk: status=%d body=%s", badChunk.Code, badChunk.Body.String())
	}
	badCompletion := authorizedRequest(handler, http.MethodPost, "/v1/uploads/"+badSession.UploadID+"/complete", tokenA, nil, nil)
	if badCompletion.Code != http.StatusBadRequest {
		t.Fatalf("invalid content signature completion status=%d, want 400", badCompletion.Code)
	}
}

func authorizedRequest(handler http.Handler, method, path, token string, body []byte, headers map[string]string) *httptest.ResponseRecorder {
	request := httptest.NewRequest(method, path, bytes.NewReader(body))
	if token != "" {
		request.Header.Set("Authorization", "Bearer "+token)
	}
	for key, value := range headers {
		request.Header.Set(key, value)
	}
	response := httptest.NewRecorder()
	handler.ServeHTTP(response, request)
	return response
}

func postOperation(t *testing.T, handler http.Handler, token, key string, body []byte) *httptest.ResponseRecorder {
	t.Helper()
	request := httptest.NewRequest(http.MethodPost, "/v1/work-order-operations", bytes.NewReader(body))
	request.Header.Set("Authorization", "Bearer "+token)
	request.Header.Set("Idempotency-Key", key)
	response := httptest.NewRecorder()
	handler.ServeHTTP(response, request)
	return response
}

func readLocalEnv(path string) (map[string]string, error) {
	contents, err := os.ReadFile(filepath.Clean(path))
	if err != nil {
		return nil, err
	}
	values := make(map[string]string)
	for _, line := range strings.Split(string(contents), "\n") {
		key, value, ok := strings.Cut(strings.TrimSpace(line), "=")
		if ok {
			values[strings.TrimSpace(key)] = strings.TrimSpace(value)
		}
	}
	return values, nil
}
