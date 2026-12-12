package api

import (
	"bytes"
	"context"
	"crypto/sha256"

	"encoding/json"
	"errors"
	"io"
	"net/http"
	"path/filepath"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

const maxOperationBodyBytes = 16 * 1024

// Server exposes the local FieldOps API. It uses database-backed sessions and
// local filesystem upload storage; this is not a production deployment design.
type Server struct {
	pool      *pgxpool.Pool
	uploadDir string
}

func New(pool *pgxpool.Pool) *Server {
	return NewWithUploadDir(pool, filepath.Join("data", "uploads"))
}

func NewWithUploadDir(pool *pgxpool.Pool, uploadDir string) *Server {
	return &Server{pool: pool, uploadDir: uploadDir}
}

func (s *Server) Handler() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /healthz", s.health)
	mux.HandleFunc("POST /v1/auth/login", s.login)
	mux.Handle("GET /v1/auth/session", s.authenticate(http.HandlerFunc(s.session)))
	mux.Handle("POST /v1/auth/logout", s.authenticate(http.HandlerFunc(s.logout)))
	mux.Handle("GET /v1/work-orders", s.authenticate(http.HandlerFunc(s.listWorkOrders)))
	mux.Handle("POST /v1/work-order-operations", s.authenticate(http.HandlerFunc(s.applyOperation)))
	mux.Handle("POST /v1/uploads", s.authenticate(http.HandlerFunc(s.beginUpload)))
	mux.Handle("GET /v1/uploads/{uploadID}/status", s.authenticate(http.HandlerFunc(s.uploadStatus)))
	mux.Handle("PUT /v1/uploads/{uploadID}", s.authenticate(http.HandlerFunc(s.writeUploadChunk)))
	mux.Handle("POST /v1/uploads/{uploadID}/complete", s.authenticate(http.HandlerFunc(s.completeUpload)))
	return securityHeaders(mux)
}

func (s *Server) authenticate(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		header := r.Header.Get("Authorization")
		token, ok := strings.CutPrefix(header, "Bearer ")
		if !ok || token == "" {
			writeError(w, http.StatusUnauthorized, "authentication_required")
			return
		}
		tokenHash := sha256.Sum256([]byte(token))
		var authenticated identity
		err := s.pool.QueryRow(r.Context(), `
			SELECT u.account_scope_id, u.display_name, s.expires_at
			FROM auth_sessions AS s
			JOIN users AS u ON u.id = s.user_id
			WHERE s.token_hash = $1 AND s.revoked_at IS NULL AND s.expires_at > now()`, tokenHash[:]).Scan(
			&authenticated.AccountScopeID, &authenticated.DisplayName, &authenticated.ExpiresAt)
		if errors.Is(err, pgx.ErrNoRows) {
			writeError(w, http.StatusUnauthorized, "invalid_credentials")
			return
		}
		if err != nil {
			writeError(w, http.StatusServiceUnavailable, "database_unavailable")
			return
		}
		ctx := context.WithValue(r.Context(), accountScopeKey{}, authenticated.AccountScopeID)
		ctx = context.WithValue(ctx, identityKey{}, authenticated)
		next.ServeHTTP(w, r.WithContext(ctx))
	})
}

type accountScopeKey struct{}

func accountScopeFromContext(ctx context.Context) string {
	scope, _ := ctx.Value(accountScopeKey{}).(string)
	return scope
}

func (s *Server) health(w http.ResponseWriter, r *http.Request) {
	ctx, cancel := context.WithTimeout(r.Context(), 2*time.Second)
	defer cancel()
	if err := s.pool.Ping(ctx); err != nil {
		writeError(w, http.StatusServiceUnavailable, "database_unavailable")
		return
	}
	writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
}

type checklistItem struct {
	ID    string `json:"id"`
	Label string `json:"label"`
}

type workOrder struct {
	ID        string          `json:"id"`
	Title     string          `json:"title"`
	Site      string          `json:"site"`
	Status    string          `json:"status"`
	Checklist []checklistItem `json:"checklist"`
}

func (s *Server) listWorkOrders(w http.ResponseWriter, r *http.Request) {
	const query = `
		SELECT w.id, w.title, w.site, w.status,
			COALESCE(
				json_agg(json_build_object('id', c.id, 'label', c.label) ORDER BY c.position)
					FILTER (WHERE c.id IS NOT NULL),
				'[]'::json
			)
		FROM work_orders AS w
		LEFT JOIN checklist_items AS c
			ON c.account_scope_id = w.account_scope_id AND c.work_order_id = w.id
		WHERE w.account_scope_id = $1
		GROUP BY w.account_scope_id, w.id
		ORDER BY w.position, w.id`

	rows, err := s.pool.Query(r.Context(), query, accountScopeFromContext(r.Context()))
	if err != nil {
		writeError(w, http.StatusInternalServerError, "database_query_failed")
		return
	}
	defer rows.Close()

	orders := make([]workOrder, 0)
	for rows.Next() {
		var order workOrder
		var checklistJSON []byte
		if err := rows.Scan(&order.ID, &order.Title, &order.Site, &order.Status, &checklistJSON); err != nil {
			writeError(w, http.StatusInternalServerError, "database_query_failed")
			return
		}
		if err := json.Unmarshal(checklistJSON, &order.Checklist); err != nil {
			writeError(w, http.StatusInternalServerError, "invalid_database_record")
			return
		}
		orders = append(orders, order)
	}
	if err := rows.Err(); err != nil {
		writeError(w, http.StatusInternalServerError, "database_query_failed")
		return
	}
	writeJSON(w, http.StatusOK, orders)
}

type operationRequest struct {
	OperationID   string                     `json:"operationId"`
	WorkOrderID   string                     `json:"workOrderId"`
	OperationType string                     `json:"operationType"`
	Payload       map[string]json.RawMessage `json:"payload"`
}

type operationResponse struct {
	OperationID      string `json:"operationId"`
	Outcome          string `json:"outcome"`
	ReasonCode       string `json:"reasonCode,omitempty"`
	ServerIsComplete *bool  `json:"serverIsComplete,omitempty"`
}

func (s *Server) applyOperation(w http.ResponseWriter, r *http.Request) {
	r.Body = http.MaxBytesReader(w, r.Body, maxOperationBodyBytes)
	decoder := json.NewDecoder(r.Body)
	decoder.DisallowUnknownFields()
	var request operationRequest
	if err := decoder.Decode(&request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_request")
		return
	}
	if err := decoder.Decode(&struct{}{}); !errors.Is(err, io.EOF) {
		writeError(w, http.StatusBadRequest, "invalid_request")
		return
	}
	if err := validateOperation(request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_operation")
		return
	}

	idempotencyKey := r.Header.Get("Idempotency-Key")
	if idempotencyKey == "" || idempotencyKey != request.OperationID {
		writeError(w, http.StatusBadRequest, "invalid_idempotency_key")
		return
	}
	canonicalRequest, err := json.Marshal(request)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid_operation")
		return
	}
	requestHash := sha256.Sum256(canonicalRequest)

	tx, err := s.pool.Begin(r.Context())
	if err != nil {
		writeError(w, http.StatusInternalServerError, "database_unavailable")
		return
	}
	defer func() { _ = tx.Rollback(context.Background()) }()

	scope := accountScopeFromContext(r.Context())
	tag, err := tx.Exec(r.Context(), `
		INSERT INTO idempotency_records (account_scope_id, idempotency_key, request_hash)
		VALUES ($1, $2, $3)
		ON CONFLICT (account_scope_id, idempotency_key) DO NOTHING`,
		scope, idempotencyKey, requestHash[:],
	)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "database_write_failed")
		return
	}
	if tag.RowsAffected() == 0 {
		s.applyReplay(w, r, tx, scope, idempotencyKey, requestHash[:])
		return
	}

	response, statusCode, applyErr := applyOperation(r.Context(), tx, scope, request)
	if applyErr != nil {
		writeError(w, http.StatusInternalServerError, "database_write_failed")
		return
	}
	responseJSON, err := json.Marshal(response)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "response_encoding_failed")
		return
	}
	if _, err := tx.Exec(r.Context(), `
		UPDATE idempotency_records
		SET response = $3::jsonb
		WHERE account_scope_id = $1 AND idempotency_key = $2`,
		scope, idempotencyKey, responseJSON,
	); err != nil {
		writeError(w, http.StatusInternalServerError, "database_write_failed")
		return
	}
	if err := tx.Commit(r.Context()); err != nil {
		writeError(w, http.StatusInternalServerError, "database_write_failed")
		return
	}
	writeJSON(w, statusCode, response)
}

func (s *Server) applyReplay(w http.ResponseWriter, r *http.Request, tx pgx.Tx, scope, key string, requestHash []byte) {
	var storedHash, storedResponse []byte
	err := tx.QueryRow(r.Context(), `
		SELECT request_hash, response
		FROM idempotency_records
		WHERE account_scope_id = $1 AND idempotency_key = $2`, scope, key,
	).Scan(&storedHash, &storedResponse)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "idempotency_lookup_failed")
		return
	}
	if !bytes.Equal(storedHash, requestHash) {
		writeJSON(w, http.StatusConflict, operationResponse{
			OperationID: key,
			Outcome:     "needs_attention",
			ReasonCode:  "idempotency_key_reused",
		})
		return
	}
	if len(storedResponse) == 0 {
		writeError(w, http.StatusServiceUnavailable, "operation_in_progress")
		return
	}
	var response operationResponse
	if err := json.Unmarshal(storedResponse, &response); err != nil {
		writeError(w, http.StatusInternalServerError, "invalid_idempotency_record")
		return
	}
	if err := tx.Commit(r.Context()); err != nil {
		writeError(w, http.StatusInternalServerError, "database_read_failed")
		return
	}
	statusCode := http.StatusOK
	if response.Outcome == "needs_attention" {
		statusCode = http.StatusConflict
	}
	writeJSON(w, statusCode, response)
}

func applyOperation(ctx context.Context, tx pgx.Tx, scope string, request operationRequest) (operationResponse, int, error) {
	var exists bool
	err := tx.QueryRow(ctx, `
		SELECT EXISTS (
			SELECT 1 FROM work_orders WHERE account_scope_id = $1 AND id = $2
		)`, scope, request.WorkOrderID).Scan(&exists)
	if err != nil {
		return operationResponse{}, 0, err
	}
	if !exists {
		return operationResponse{
			OperationID: request.OperationID,
			Outcome:     "needs_attention",
			ReasonCode:  "work_order_unavailable",
		}, http.StatusConflict, nil
	}

	switch request.OperationType {
	case "save_note":
		var note string
		if err := json.Unmarshal(request.Payload["note"], &note); err != nil {
			return operationResponse{}, 0, err
		}
		_, err = tx.Exec(ctx, `
			INSERT INTO work_order_notes (account_scope_id, work_order_id, note)
			VALUES ($1, $2, $3)
			ON CONFLICT (account_scope_id, work_order_id)
			DO UPDATE SET note = EXCLUDED.note, updated_at = now()`,
			scope, request.WorkOrderID, note,
		)
	case "set_checklist_item":
		var payload struct {
			ItemID     string `json:"itemId"`
			IsComplete bool   `json:"isComplete"`
		}
		if err := json.Unmarshal(payloadBytes(request.Payload), &payload); err != nil {
			return operationResponse{}, 0, err
		}
		var itemExists bool
		err = tx.QueryRow(ctx, `
			SELECT EXISTS (
				SELECT 1 FROM checklist_items
				WHERE account_scope_id = $1 AND work_order_id = $2 AND id = $3
			)`, scope, request.WorkOrderID, payload.ItemID).Scan(&itemExists)
		if err != nil {
			return operationResponse{}, 0, err
		}
		if !itemExists {
			return operationResponse{
				OperationID: request.OperationID,
				Outcome:     "needs_attention",
				ReasonCode:  "checklist_item_unavailable",
			}, http.StatusConflict, nil
		}
		_, err = tx.Exec(ctx, `
			INSERT INTO checklist_answers (
				account_scope_id, work_order_id, checklist_item_id, is_complete
			) VALUES ($1, $2, $3, $4)
			ON CONFLICT (account_scope_id, work_order_id, checklist_item_id)
			DO UPDATE SET is_complete = EXCLUDED.is_complete, updated_at = now()`,
			scope, request.WorkOrderID, payload.ItemID, payload.IsComplete,
		)
	default:
		return operationResponse{}, 0, errors.New("unsupported operation")
	}
	if err != nil {
		return operationResponse{}, 0, err
	}
	return operationResponse{OperationID: request.OperationID, Outcome: "accepted"}, http.StatusOK, nil
}

func validateOperation(request operationRequest) error {
	if !validIdentifier(request.OperationID) || !validIdentifier(request.WorkOrderID) {
		return errors.New("invalid identifier")
	}
	switch request.OperationType {
	case "save_note":
		if len(request.Payload) != 1 {
			return errors.New("invalid note payload")
		}
		var note string
		if err := json.Unmarshal(request.Payload["note"], &note); err != nil || utf8.RuneCountInString(note) > 4000 {
			return errors.New("invalid note")
		}
	case "set_checklist_item":
		if len(request.Payload) != 2 {
			return errors.New("invalid checklist payload")
		}
		var payload struct {
			ItemID     string `json:"itemId"`
			IsComplete *bool  `json:"isComplete"`
		}
		if err := json.Unmarshal(payloadBytes(request.Payload), &payload); err != nil ||
			!validIdentifier(payload.ItemID) || payload.IsComplete == nil {
			return errors.New("invalid checklist payload")
		}
	default:
		return errors.New("unsupported operation")
	}
	return nil
}

func payloadBytes(payload map[string]json.RawMessage) []byte {
	encoded, _ := json.Marshal(payload)
	return encoded
}

func validIdentifier(value string) bool {
	if len(value) == 0 || len(value) > 128 {
		return false
	}
	for _, char := range value {
		if !(char >= 'a' && char <= 'z') &&
			!(char >= 'A' && char <= 'Z') &&
			!(char >= '0' && char <= '9') && char != '-' && char != '_' && char != '.' {
			return false
		}
	}
	return true
}

func securityHeaders(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("X-Content-Type-Options", "nosniff")
		w.Header().Set("Cache-Control", "no-store")
		next.ServeHTTP(w, r)
	})
}

func writeError(w http.ResponseWriter, status int, code string) {
	writeJSON(w, status, map[string]string{"error": code})
}

func writeJSON(w http.ResponseWriter, status int, value any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(value)
}
