package main

import (
	"encoding/json"
	"io"
	"log"
	"mime"
	"net/http"
	"os"
	"path/filepath"
	"time"
)

const address = "127.0.0.1:7791"

type node struct {
	Name      string `json:"name"`
	ClassName string `json:"className"`
	Children  []node `json:"children,omitempty"`
}

type snapshot struct {
	PlaceName   string `json:"placeName"`
	PlaceID     int64  `json:"placeId"`
	GeneratedAt string `json:"generatedAt"`
	Tree        []node `json:"tree"`
}

// A failed export must leave the previous complete snapshot readable.
func save(path string, data snapshot) error {
	dir := filepath.Dir(path)
	if err := os.MkdirAll(dir, 0755); err != nil {
		return err
	}
	file, err := os.CreateTemp(dir, "datamodel-*.tmp")
	if err != nil {
		return err
	}
	defer os.Remove(file.Name())
	encoder := json.NewEncoder(file)
	encoder.SetIndent("", "  ")
	if err := encoder.Encode(data); err != nil {
		file.Close()
		return err
	}
	if err := file.Close(); err != nil {
		return err
	}
	return os.Rename(file.Name(), path)
}

func routes(path string) http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /health", func(w http.ResponseWriter, _ *http.Request) {
		io.WriteString(w, "superhero-pet snapshot ready\n")
	})
	mux.HandleFunc("POST /superhero-pet/snapshot", func(w http.ResponseWriter, r *http.Request) {
		mediaType, _, err := mime.ParseMediaType(r.Header.Get("Content-Type"))
		if err != nil || mediaType != "application/json" {
			http.Error(w, "application/json required", http.StatusUnsupportedMediaType)
			return
		}
		r.Body = http.MaxBytesReader(w, r.Body, 8<<20)
		decoder := json.NewDecoder(r.Body)
		decoder.DisallowUnknownFields()
		var data snapshot
		if err := decoder.Decode(&data); err != nil || len(data.Tree) == 0 || data.PlaceName == "" {
			http.Error(w, "invalid hierarchy snapshot", http.StatusBadRequest)
			return
		}
		if err := decoder.Decode(new(any)); err != io.EOF {
			http.Error(w, "expected one snapshot", http.StatusBadRequest)
			return
		}
		if err := save(path, data); err != nil {
			log.Printf("save snapshot: %v", err)
			http.Error(w, "could not save snapshot", http.StatusInternalServerError)
			return
		}
		w.WriteHeader(http.StatusNoContent)
	})
	return mux
}

func main() {
	// The module lives directly below the repository root.
	if _, err := os.Stat("plugin.project.json"); err != nil {
		log.Fatal("start the receiver from the repository root with go -C service run .")
	}
	path := filepath.Join("..", "build", "datamodel.snapshot.json")
	server := &http.Server{
		Addr:         address,
		Handler:      routes(path),
		ReadTimeout:  15 * time.Second,
		WriteTimeout: 15 * time.Second,
	}
	log.Printf("listening at http://%s; exporting to %s", address, path)
	log.Fatal(server.ListenAndServe())
}
