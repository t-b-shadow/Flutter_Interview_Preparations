package main

import (
	"bufio"
	"context"
	"errors"
	"fmt"
	"log"
	"net/http"
	"os"
	"os/signal"
	"path/filepath"
	"strings"
	"syscall"
	"time"

	"fieldops/backend/internal/api"
	"fieldops/backend/internal/database"
)

func main() {
	if err := loadLocalEnv(".env.local"); err != nil {
		log.Fatal(err)
	}

	databaseURL := strings.TrimSpace(os.Getenv("FIELDOPS_DATABASE_URL"))
	if databaseURL == "" {
		log.Fatal("FIELDOPS_DATABASE_URL must be set")
	}
	usernameA := strings.TrimSpace(os.Getenv("FIELDOPS_USER_A"))
	passwordA := os.Getenv("FIELDOPS_PASSWORD_A")
	usernameB := strings.TrimSpace(os.Getenv("FIELDOPS_USER_B"))
	passwordB := os.Getenv("FIELDOPS_PASSWORD_B")
	if usernameA == "" || usernameB == "" || usernameA == usernameB ||
		len(passwordA) < 12 || len(passwordB) < 12 || passwordA == passwordB {
		log.Fatal("configure two distinct local usernames and passwords of at least 12 characters")
	}

	addr := strings.TrimSpace(os.Getenv("FIELDOPS_ADDR"))
	if addr == "" {
		addr = "127.0.0.1:8080"
	}

	startupCtx, cancelStartup := context.WithTimeout(context.Background(), 10*time.Second)
	pool, err := database.Open(startupCtx, databaseURL)
	cancelStartup()
	if err != nil {
		log.Fatalf("database startup failed: %v", err)
	}
	defer pool.Close()
	provisionCtx, cancelProvision := context.WithTimeout(context.Background(), 10*time.Second)
	err = api.ProvisionLocalUsers(provisionCtx, pool, []api.LocalUser{
		{Username: usernameA, Password: passwordA, AccountScope: "demo-account-a", DisplayName: "Demo technician A"},
		{Username: usernameB, Password: passwordB, AccountScope: "demo-account-b", DisplayName: "Demo technician B"},
	})
	cancelProvision()
	if err != nil {
		log.Fatalf("provision local users: %v", err)
	}

	uploadDir := strings.TrimSpace(os.Getenv("FIELDOPS_UPLOAD_DIR"))
	if uploadDir == "" {
		uploadDir = filepath.Join("data", "uploads")
	}

	service := &http.Server{
		Addr:              addr,
		Handler:           api.NewWithUploadDir(pool, uploadDir).Handler(),
		ReadHeaderTimeout: 5 * time.Second,
		ReadTimeout:       15 * time.Second,
		WriteTimeout:      20 * time.Second,
		IdleTimeout:       60 * time.Second,
	}

	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	serverErrors := make(chan error, 1)
	go func() {
		log.Printf("FieldOps local API listening on %s", addr)
		serverErrors <- service.ListenAndServe()
	}()

	select {
	case err := <-serverErrors:
		if !errors.Is(err, http.ErrServerClosed) {
			log.Fatalf("HTTP server failed: %v", err)
		}
	case <-ctx.Done():
		shutdownCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		defer cancel()
		if err := service.Shutdown(shutdownCtx); err != nil {
			log.Printf("graceful shutdown failed: %v", err)
		}
	}
}

func loadLocalEnv(path string) error {
	file, err := os.Open(filepath.Clean(path))
	if errors.Is(err, os.ErrNotExist) {
		return nil
	}
	if err != nil {
		return fmt.Errorf("open local environment file: %w", err)
	}
	defer file.Close()

	scanner := bufio.NewScanner(file)
	for lineNumber := 1; scanner.Scan(); lineNumber++ {
		line := strings.TrimSpace(scanner.Text())
		if line == "" || strings.HasPrefix(line, "#") {
			continue
		}
		key, value, ok := strings.Cut(line, "=")
		key = strings.TrimSpace(key)
		value = strings.TrimSpace(value)
		if !ok || key == "" {
			return fmt.Errorf("invalid environment entry on line %d", lineNumber)
		}
		if len(value) >= 2 && ((value[0] == '"' && value[len(value)-1] == '"') || (value[0] == '\'' && value[len(value)-1] == '\'')) {
			value = value[1 : len(value)-1]
		}
		if _, exists := os.LookupEnv(key); !exists {
			if err := os.Setenv(key, value); err != nil {
				return fmt.Errorf("set environment variable %s: %w", key, err)
			}
		}
	}
	if err := scanner.Err(); err != nil {
		return fmt.Errorf("read local environment file: %w", err)
	}
	return nil
}
