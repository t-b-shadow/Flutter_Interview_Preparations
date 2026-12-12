package api

import (
	"bytes"
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"errors"

	"io"
	"net/http"
	"os"
	"path/filepath"
	"regexp"
	"strconv"

	"github.com/jackc/pgx/v5"
)

const maxUploadBytes = 10 << 20

var contentRangePattern = regexp.MustCompile(`^bytes ([0-9]+)-([0-9]+)/([0-9]+)$`)

var allowedContentTypes = map[string]bool{
	"image/jpeg": true,
	"image/png":  true,
	"image/webp": true,
	"image/heic": true,
}

type uploadRequest struct {
	AttachmentID string `json:"attachmentId"`
	WorkOrderID  string `json:"workOrderId"`
	ContentType  string `json:"contentType"`
	SizeBytes    int64  `json:"sizeBytes"`
}

type uploadRecord struct {
	ID                 string
	AttachmentID       string
	WorkOrderID        string
	ContentType        string
	Size               int64
	Offset             int64
	Completed          bool
	RemoteAttachmentID string
}

func (s *Server) beginUpload(w http.ResponseWriter, r *http.Request) {
	var request uploadRequest
	if err := decodeJSON(w, r, 8*1024, &request); err != nil ||
		!validIdentifier(request.AttachmentID) || !validIdentifier(request.WorkOrderID) ||
		!allowedContentTypes[request.ContentType] || request.SizeBytes < 1 || request.SizeBytes > maxUploadBytes {
		writeError(w, http.StatusBadRequest, "invalid_upload_metadata")
		return
	}
	key := r.Header.Get("Idempotency-Key")
	if key == "" || key != request.AttachmentID {
		writeError(w, http.StatusBadRequest, "invalid_idempotency_key")
		return
	}

	ctx := r.Context()
	scope := accountScopeFromContext(ctx)
	var assigned bool
	if err := s.pool.QueryRow(ctx, `SELECT EXISTS (
		SELECT 1 FROM work_orders WHERE account_scope_id = $1 AND id = $2
	)`, scope, request.WorkOrderID).Scan(&assigned); err != nil {
		writeError(w, http.StatusInternalServerError, "database_query_failed")
		return
	}
	if !assigned {
		writeError(w, http.StatusNotFound, "work_order_unavailable")
		return
	}

	tx, err := s.pool.Begin(ctx)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "database_unavailable")
		return
	}
	defer func() { _ = tx.Rollback(context.Background()) }()

	newID, err := randomUploadID()
	if err != nil {
		writeError(w, http.StatusInternalServerError, "upload_creation_failed")
		return
	}
	_, err = tx.Exec(ctx, `
		INSERT INTO uploads (upload_id, account_scope_id, attachment_id, work_order_id, content_type, size_bytes)
		VALUES ($1, $2, $3, $4, $5, $6)
		ON CONFLICT (account_scope_id, attachment_id) DO NOTHING`,
		newID, scope, request.AttachmentID, request.WorkOrderID, request.ContentType, request.SizeBytes)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "upload_creation_failed")
		return
	}
	record, err := selectUpload(ctx, tx, scope, request.AttachmentID, "")
	if err != nil {
		writeError(w, http.StatusInternalServerError, "upload_lookup_failed")
		return
	}
	if record.WorkOrderID != request.WorkOrderID || record.ContentType != request.ContentType || record.Size != request.SizeBytes {
		writeError(w, http.StatusConflict, "attachment_id_reused")
		return
	}
	if err := os.MkdirAll(s.uploadDir, 0o700); err != nil {
		writeError(w, http.StatusInternalServerError, "upload_storage_unavailable")
		return
	}
	file, err := os.OpenFile(s.blobPath(record.ID), os.O_CREATE|os.O_EXCL|os.O_WRONLY, 0o600)
	if err != nil && !errors.Is(err, os.ErrExist) {
		writeError(w, http.StatusInternalServerError, "upload_storage_unavailable")
		return
	}
	if file != nil {
		if err := file.Close(); err != nil {
			writeError(w, http.StatusInternalServerError, "upload_storage_unavailable")
			return
		}
	}
	if err := tx.Commit(ctx); err != nil {
		writeError(w, http.StatusInternalServerError, "upload_creation_failed")
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"uploadId": record.ID, "offset": record.Offset})
}

func (s *Server) uploadStatus(w http.ResponseWriter, r *http.Request) {
	record, err := s.findUpload(r.Context(), accountScopeFromContext(r.Context()), r.PathValue("uploadID"))
	if errors.Is(err, pgx.ErrNoRows) {
		writeError(w, http.StatusNotFound, "upload_not_found")
		return
	}
	if err != nil {
		writeError(w, http.StatusInternalServerError, "upload_lookup_failed")
		return
	}
	writeJSON(w, http.StatusOK, map[string]int64{"offset": record.Offset})
}

func (s *Server) writeUploadChunk(w http.ResponseWriter, r *http.Request) {
	r.Body = http.MaxBytesReader(w, r.Body, maxUploadBytes)
	body, err := io.ReadAll(r.Body)
	if err != nil || len(body) == 0 {
		writeError(w, http.StatusBadRequest, "invalid_upload_chunk")
		return
	}
	match := contentRangePattern.FindStringSubmatch(r.Header.Get("Content-Range"))
	if match == nil || r.Header.Get("Content-Type") != "application/octet-stream" {
		writeError(w, http.StatusBadRequest, "invalid_content_range")
		return
	}
	start, e1 := strconv.ParseInt(match[1], 10, 64)
	end, e2 := strconv.ParseInt(match[2], 10, 64)
	total, e3 := strconv.ParseInt(match[3], 10, 64)
	if e1 != nil || e2 != nil || e3 != nil || start < 0 || end < start || total < 1 ||
		int64(len(body)) != end-start+1 || total > maxUploadBytes {
		writeError(w, http.StatusBadRequest, "invalid_content_range")
		return
	}

	ctx := r.Context()
	tx, err := s.pool.Begin(ctx)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "database_unavailable")
		return
	}
	defer func() { _ = tx.Rollback(context.Background()) }()
	record, err := selectUpload(ctx, tx, accountScopeFromContext(ctx), "", r.PathValue("uploadID"))
	if errors.Is(err, pgx.ErrNoRows) {
		writeError(w, http.StatusNotFound, "upload_not_found")
		return
	}
	if err != nil {
		writeError(w, http.StatusInternalServerError, "upload_lookup_failed")
		return
	}
	if record.Completed {
		writeError(w, http.StatusConflict, "upload_already_completed")
		return
	}
	if total != record.Size || end >= total {
		writeError(w, http.StatusBadRequest, "invalid_content_range")
		return
	}
	path := s.blobPath(record.ID)
	if start < record.Offset {
		if end >= record.Offset || !fileRangeEquals(path, start, body) {
			writeError(w, http.StatusConflict, "upload_offset_conflict")
			return
		}
		if err := tx.Commit(ctx); err != nil {
			writeError(w, http.StatusInternalServerError, "database_read_failed")
			return
		}
		writeJSON(w, http.StatusOK, map[string]int64{"nextOffset": record.Offset})
		return
	}
	if start != record.Offset {
		writeError(w, http.StatusConflict, "upload_offset_conflict")
		return
	}
	if err := replaceBlobRange(path, record.Offset, body); err != nil {
		writeError(w, http.StatusInternalServerError, "upload_storage_failed")
		return
	}
	nextOffset := end + 1
	if _, err := tx.Exec(ctx, `UPDATE uploads SET offset_bytes = $2, updated_at = now() WHERE upload_id = $1`, record.ID, nextOffset); err != nil {
		writeError(w, http.StatusInternalServerError, "upload_progress_failed")
		return
	}
	if err := tx.Commit(ctx); err != nil {
		writeError(w, http.StatusInternalServerError, "upload_progress_failed")
		return
	}
	writeJSON(w, http.StatusOK, map[string]int64{"nextOffset": nextOffset})
}

func (s *Server) completeUpload(w http.ResponseWriter, r *http.Request) {
	ctx := r.Context()
	tx, err := s.pool.Begin(ctx)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "database_unavailable")
		return
	}
	defer func() { _ = tx.Rollback(context.Background()) }()
	record, err := selectUpload(ctx, tx, accountScopeFromContext(ctx), "", r.PathValue("uploadID"))
	if errors.Is(err, pgx.ErrNoRows) {
		writeError(w, http.StatusNotFound, "upload_not_found")
		return
	}
	if err != nil {
		writeError(w, http.StatusInternalServerError, "upload_lookup_failed")
		return
	}
	if record.Completed {
		if err := tx.Commit(ctx); err != nil {
			writeError(w, http.StatusInternalServerError, "upload_lookup_failed")
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"remoteAttachmentId": record.RemoteAttachmentID})
		return
	}
	if record.Offset != record.Size {
		writeError(w, http.StatusConflict, "upload_incomplete")
		return
	}
	data, err := os.ReadFile(s.blobPath(record.ID))
	if err != nil || int64(len(data)) != record.Size || !validContentSignature(record.ContentType, data) {
		writeError(w, http.StatusBadRequest, "invalid_attachment_content")
		return
	}
	digest := sha256.Sum256(data)
	remoteID, err := randomUploadID()
	if err != nil {
		writeError(w, http.StatusInternalServerError, "upload_completion_failed")
		return
	}
	_, err = tx.Exec(ctx, `
		UPDATE uploads SET completed_at = now(), content_sha256 = $2,
			remote_attachment_id = $3, updated_at = now()
		WHERE upload_id = $1`, record.ID, digest[:], "remote-"+remoteID)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "upload_completion_failed")
		return
	}
	if err := tx.Commit(ctx); err != nil {
		writeError(w, http.StatusInternalServerError, "upload_completion_failed")
		return
	}
	writeJSON(w, http.StatusOK, map[string]string{"remoteAttachmentId": "remote-" + remoteID})
}

func (s *Server) findUpload(ctx context.Context, scope, uploadID string) (uploadRecord, error) {
	tx, err := s.pool.Begin(ctx)
	if err != nil {
		return uploadRecord{}, err
	}
	defer func() { _ = tx.Rollback(context.Background()) }()
	record, err := selectUpload(ctx, tx, scope, "", uploadID)
	if err != nil {
		return uploadRecord{}, err
	}
	if err := tx.Commit(ctx); err != nil {
		return uploadRecord{}, err
	}
	return record, nil
}

func selectUpload(ctx context.Context, tx pgx.Tx, scope, attachmentID, uploadID string) (uploadRecord, error) {
	var record uploadRecord
	query := `SELECT upload_id, attachment_id, work_order_id, content_type, size_bytes,
		offset_bytes, completed_at IS NOT NULL, COALESCE(remote_attachment_id, '')
		FROM uploads WHERE account_scope_id = $1 AND `
	arg := uploadID
	if attachmentID != "" {
		query += `attachment_id = $2 FOR UPDATE`
		arg = attachmentID
	} else {
		query += `upload_id = $2 FOR UPDATE`
	}
	err := tx.QueryRow(ctx, query, scope, arg).Scan(&record.ID, &record.AttachmentID, &record.WorkOrderID,
		&record.ContentType, &record.Size, &record.Offset, &record.Completed, &record.RemoteAttachmentID)
	return record, err
}

func (s *Server) blobPath(uploadID string) string {
	return filepath.Join(s.uploadDir, uploadID+".blob")
}

func randomUploadID() (string, error) {
	value := make([]byte, 16)
	if _, err := rand.Read(value); err != nil {
		return "", err
	}
	return hex.EncodeToString(value), nil
}

func fileRangeEquals(path string, offset int64, expected []byte) bool {
	file, err := os.Open(path)
	if err != nil {
		return false
	}
	defer file.Close()
	actual := make([]byte, len(expected))
	_, err = file.ReadAt(actual, offset)
	return err == nil && bytes.Equal(actual, expected)
}

// Each request holds the upload row lock. The replacement is fsynced and renamed
// before the database offset commits, so recovery can safely truncate any
// filesystem-ahead bytes to the committed offset on the next write.
func replaceBlobRange(path string, committedOffset int64, chunk []byte) error {
	source, err := os.Open(path)
	if err != nil && !errors.Is(err, os.ErrNotExist) {
		return err
	}
	defer func() {
		if source != nil {
			_ = source.Close()
		}
	}()
	if source == nil && committedOffset > 0 {
		return errors.New("upload blob is missing before committed offset")
	}
	temporary, err := os.CreateTemp(filepath.Dir(path), ".upload-*.tmp")
	if err != nil {
		return err
	}
	temporaryName := temporary.Name()
	defer os.Remove(temporaryName)
	if source != nil && committedOffset > 0 {
		copied, err := io.CopyN(temporary, source, committedOffset)
		if err != nil || copied != committedOffset {
			_ = temporary.Close()
			return errors.New("stored upload is shorter than committed offset")
		}
	}
	if _, err := temporary.Write(chunk); err != nil {
		_ = temporary.Close()
		return err
	}
	if err := temporary.Sync(); err != nil {
		_ = temporary.Close()
		return err
	}
	if err := temporary.Close(); err != nil {
		return err
	}
	if source != nil {
		if err := source.Close(); err != nil {
			return err
		}
		source = nil
	}
	return os.Rename(temporaryName, path)
}

func validContentSignature(contentType string, data []byte) bool {
	switch contentType {
	case "image/jpeg":
		return len(data) >= 3 && bytes.Equal(data[:3], []byte{0xff, 0xd8, 0xff})
	case "image/png":
		return len(data) >= 8 && bytes.Equal(data[:8], []byte{0x89, 'P', 'N', 'G', 0x0d, 0x0a, 0x1a, 0x0a})
	case "image/webp":
		return len(data) >= 12 && string(data[:4]) == "RIFF" && string(data[8:12]) == "WEBP"
	case "image/heic":
		if len(data) < 12 || string(data[4:8]) != "ftyp" {
			return false
		}
		brand := string(data[8:12])
		return brand == "heic" || brand == "heif" || brand == "heix" || brand == "hevc" || brand == "hevx" || brand == "mif1" || brand == "msf1"
	default:
		return false
	}
}
