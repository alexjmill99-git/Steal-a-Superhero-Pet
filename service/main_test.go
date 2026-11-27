package main

import (
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestExportReplacesOnlyCompleteSnapshots(t *testing.T) {
	path := filepath.Join(t.TempDir(), "build", "datamodel.snapshot.json")
	handler := routes(path)
	export := func(body string, status int) {
		t.Helper()
		request := httptest.NewRequest("POST", "/superhero-pet/snapshot", strings.NewReader(body))
		request.Header.Set("Content-Type", "application/json")
		recorder := httptest.NewRecorder()
		handler.ServeHTTP(recorder, request)
		if recorder.Code != status {
			t.Fatalf("got HTTP %d: %s", recorder.Code, recorder.Body.String())
		}
	}
	export(`{"placeName":"Pet","tree":[{"name":"First","className":"Folder"}]}`, http.StatusNoContent)
	export(`{"placeName":"Pet","tree":[{"name":"Second","className":"Folder"}]}`, http.StatusNoContent)
	export(`{"placeName":"Pet","tree":[{"name":"Third","source":"ignored"}]}`, http.StatusBadRequest)
	saved, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(string(saved), `"Second"`) || strings.Contains(string(saved), `"First"`) {
		t.Fatalf("unexpected last snapshot: %s", saved)
	}
}
