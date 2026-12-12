package api

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"golang.org/x/crypto/bcrypt"
)

const sessionLifetime = 24 * time.Hour

type LocalUser struct {
	Username     string
	Password     string
	AccountScope string
	DisplayName  string
}

type identity struct {
	AccountScopeID string    `json:"accountScopeId"`
	DisplayName    string    `json:"displayName"`
	ExpiresAt      time.Time `json:"expiresAt"`
}

// ProvisionLocalUsers hashes credentials before storing them. These fixed scopes
// deliberately match the two local demo tenants and are not a production IAM flow.
func ProvisionLocalUsers(ctx context.Context, pool *pgxpool.Pool, users []LocalUser) error {
	for _, user := range users {
		if strings.TrimSpace(user.Username) == "" || len(user.Password) < 12 ||
			user.AccountScope == "" || user.DisplayName == "" {
			return errors.New("local user credentials are incomplete or too short")
		}
		hash, err := bcrypt.GenerateFromPassword([]byte(user.Password), bcrypt.DefaultCost)
		if err != nil {
			return err
		}
		tx, err := pool.Begin(ctx)
		if err != nil {
			return err
		}
		var userID int64
		var oldHash, oldScope string
		err = tx.QueryRow(ctx, `
			SELECT id, password_hash, account_scope_id
			FROM users WHERE username = $1 FOR UPDATE`, user.Username,
		).Scan(&userID, &oldHash, &oldScope)
		if errors.Is(err, pgx.ErrNoRows) {
			_, err = tx.Exec(ctx, `
				INSERT INTO users (username, password_hash, account_scope_id, display_name)
				VALUES ($1, $2, $3, $4)`,
				user.Username, string(hash), user.AccountScope, user.DisplayName)
		} else if err == nil {
			credentialsChanged := oldScope != user.AccountScope ||
				bcrypt.CompareHashAndPassword([]byte(oldHash), []byte(user.Password)) != nil
			if credentialsChanged {
				_, err = tx.Exec(ctx, `
						UPDATE auth_sessions SET revoked_at = COALESCE(revoked_at, now())
						WHERE user_id = $1 AND revoked_at IS NULL`, userID)
			}
			if err == nil && credentialsChanged {
				_, err = tx.Exec(ctx, `
						UPDATE users SET password_hash = $2, account_scope_id = $3,
							display_name = $4, updated_at = now() WHERE id = $1`,
					userID, string(hash), user.AccountScope, user.DisplayName)
			} else if err == nil {
				_, err = tx.Exec(ctx, `
						UPDATE users SET display_name = $2, updated_at = now() WHERE id = $1`,
					userID, user.DisplayName)
			}
		}
		if err != nil {
			_ = tx.Rollback(ctx)
			return err
		}
		if err := tx.Commit(ctx); err != nil {
			return err
		}
	}
	return nil
}

func (s *Server) login(w http.ResponseWriter, r *http.Request) {
	var request struct {
		Username string `json:"username"`
		Password string `json:"password"`
	}
	if err := decodeJSON(w, r, 8*1024, &request); err != nil ||
		strings.TrimSpace(request.Username) == "" || request.Password == "" {
		writeError(w, http.StatusBadRequest, "invalid_request")
		return
	}

	var userID int64
	var passwordHash, scope, displayName string
	err := s.pool.QueryRow(r.Context(), `
		SELECT id, password_hash, account_scope_id, display_name
		FROM users WHERE username = $1`, strings.TrimSpace(request.Username)).Scan(
		&userID, &passwordHash, &scope, &displayName)
	if errors.Is(err, pgx.ErrNoRows) {
		writeError(w, http.StatusUnauthorized, "invalid_credentials")
		return
	}
	if err != nil {
		writeError(w, http.StatusServiceUnavailable, "database_unavailable")
		return
	}
	if bcrypt.CompareHashAndPassword([]byte(passwordHash), []byte(request.Password)) != nil {
		writeError(w, http.StatusUnauthorized, "invalid_credentials")
		return
	}

	tokenBytes := make([]byte, 32)
	if _, err := rand.Read(tokenBytes); err != nil {
		writeError(w, http.StatusInternalServerError, "session_creation_failed")
		return
	}
	token := hex.EncodeToString(tokenBytes)
	tokenHash := sha256.Sum256([]byte(token))
	expiresAt := time.Now().UTC().Add(sessionLifetime)
	if _, err := s.pool.Exec(r.Context(), `
		INSERT INTO auth_sessions (token_hash, user_id, expires_at)
		VALUES ($1, $2, $3)`, tokenHash[:], userID, expiresAt); err != nil {
		writeError(w, http.StatusInternalServerError, "session_creation_failed")
		return
	}
	writeJSON(w, http.StatusOK, struct {
		AccessToken string `json:"accessToken"`
		identity
	}{AccessToken: token, identity: identity{AccountScopeID: scope, DisplayName: displayName, ExpiresAt: expiresAt}})
}

func (s *Server) session(w http.ResponseWriter, r *http.Request) {
	writeJSON(w, http.StatusOK, sessionIdentity(r))
}

func (s *Server) logout(w http.ResponseWriter, r *http.Request) {
	token := bearerToken(r)
	hash := sha256.Sum256([]byte(token))
	_, err := s.pool.Exec(r.Context(), `
		UPDATE auth_sessions SET revoked_at = COALESCE(revoked_at, now())
		WHERE token_hash = $1`, hash[:])
	if err != nil {
		writeError(w, http.StatusInternalServerError, "session_revocation_failed")
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func sessionIdentity(r *http.Request) identity {
	value, _ := r.Context().Value(identityKey{}).(identity)
	return value
}

type identityKey struct{}

func bearerToken(r *http.Request) string {
	token, _ := strings.CutPrefix(r.Header.Get("Authorization"), "Bearer ")
	return token
}

func decodeJSON(w http.ResponseWriter, r *http.Request, limit int64, destination any) error {
	r.Body = http.MaxBytesReader(w, r.Body, limit)
	decoder := json.NewDecoder(r.Body)
	decoder.DisallowUnknownFields()
	if err := decoder.Decode(destination); err != nil {
		return err
	}
	if err := decoder.Decode(&struct{}{}); !errors.Is(err, io.EOF) {
		return errors.New("request must contain one JSON value")
	}
	return nil
}
