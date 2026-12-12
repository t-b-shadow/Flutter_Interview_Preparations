package api

import (
	"encoding/json"
	"testing"
)

func TestValidContentSignature(t *testing.T) {
	tests := []struct {
		name        string
		contentType string
		data        []byte
		want        bool
	}{
		{
			name:        "valid PNG",
			contentType: "image/png",
			data:        []byte{0x89, 'P', 'N', 'G', 0x0d, 0x0a, 0x1a, 0x0a},
			want:        true,
		},
		{
			name:        "invalid PNG",
			contentType: "image/png",
			data:        []byte("not a PNG"),
		},
		{
			name:        "HEIF brand",
			contentType: "image/heic",
			data:        []byte{0, 0, 0, 0x18, 'f', 't', 'y', 'p', 'h', 'e', 'i', 'f'},
			want:        true,
		},
		{
			name:        "HEIC brand",
			contentType: "image/heic",
			data:        []byte{0, 0, 0, 0x18, 'f', 't', 'y', 'p', 'h', 'e', 'i', 'c'},
			want:        true,
		},
		{
			name:        "unsupported ISO base media brand",
			contentType: "image/heic",
			data:        []byte{0, 0, 0, 0x18, 'f', 't', 'y', 'p', 'x', 'x', 'x', 'x'},
		},
		{
			name:        "truncated HEIF signature",
			contentType: "image/heic",
			data:        []byte{0, 0, 0, 0x18, 'f', 't', 'y', 'p'},
		},
	}

	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			if got := validContentSignature(test.contentType, test.data); got != test.want {
				t.Fatalf("validContentSignature(%q, %x) = %v, want %v", test.contentType, test.data, got, test.want)
			}
		})
	}
}

func TestValidateOperationPayloads(t *testing.T) {
	tests := []struct {
		name    string
		request operationRequest
		wantErr bool
	}{
		{
			name: "valid note",
			request: operationRequest{
				OperationID:   "op-1",
				WorkOrderID:   "WO-1042",
				OperationType: "save_note",
				Payload:       map[string]json.RawMessage{"note": json.RawMessage(`"Technician note"`)},
			},
		},
		{
			name: "valid checklist",
			request: operationRequest{
				OperationID:   "op-2",
				WorkOrderID:   "WO-1042",
				OperationType: "set_checklist_item",
				Payload: map[string]json.RawMessage{
					"itemId":     json.RawMessage(`"visual-inspection"`),
					"isComplete": json.RawMessage(`false`),
				},
			},
		},
		{
			name: "missing checklist value",
			request: operationRequest{
				OperationID:   "op-3",
				WorkOrderID:   "WO-1042",
				OperationType: "set_checklist_item",
				Payload: map[string]json.RawMessage{
					"itemId": json.RawMessage(`"visual-inspection"`),
				},
			},
			wantErr: true,
		},
		{
			name: "unknown note property",
			request: operationRequest{
				OperationID:   "op-4",
				WorkOrderID:   "WO-1042",
				OperationType: "save_note",
				Payload: map[string]json.RawMessage{
					"note":  json.RawMessage(`"note"`),
					"extra": json.RawMessage(`true`),
				},
			},
			wantErr: true,
		},
		{
			name: "invalid identifier",
			request: operationRequest{
				OperationID:   "../op",
				WorkOrderID:   "WO-1042",
				OperationType: "save_note",
				Payload:       map[string]json.RawMessage{"note": json.RawMessage(`"note"`)},
			},
			wantErr: true,
		},
	}

	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			err := validateOperation(test.request)
			if (err != nil) != test.wantErr {
				t.Fatalf("validateOperation() error = %v, wantErr %v", err, test.wantErr)
			}
		})
	}
}
