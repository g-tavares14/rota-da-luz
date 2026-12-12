package routemap

import (
	"bytes"
	"compress/gzip"
	"crypto/sha256"
	"encoding/binary"
	"encoding/hex"
	"errors"
	"io"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"testing"

	"github.com/g-tavares14/rota-da-luz/api/internal/route"
)

const testAttribution = "© colaboradores do OpenStreetMap, Overture Maps Foundation"

// fakeFile monta um PMTiles v3 mínimo: cabeçalho, metadados e uns bytes de
// "tiles". change mexe no cabeçalho ou nos metadados antes de gravar.
type fakeFile struct {
	header      []byte
	metadata    []byte
	compression byte
	tiles       []byte
}

func newFakeFile() *fakeFile {
	h := make([]byte, headerLen)
	copy(h, magic)
	h[len(magic)] = specVersion
	h[offTileType] = tileTypeMVT
	h[offMinZoom] = 8
	h[offMaxZoom] = 15
	return &fakeFile{
		header:      h,
		metadata:    []byte(`{"name":"Rota da Luz","attribution":"` + testAttribution + `"}`),
		compression: compressionGzip,
		tiles:       bytes.Repeat([]byte{0x1a, 0x2b}, 500),
	}
}

func (f *fakeFile) bytes(t *testing.T) []byte {
	t.Helper()
	meta := f.metadata
	if f.compression == compressionGzip {
		var buf bytes.Buffer
		zw := gzip.NewWriter(&buf)
		if _, err := zw.Write(meta); err != nil {
			t.Fatal(err)
		}
		if err := zw.Close(); err != nil {
			t.Fatal(err)
		}
		meta = buf.Bytes()
	}
	h := bytes.Clone(f.header)
	h[offInternalComp] = f.compression
	if binary.LittleEndian.Uint64(h[offMetadataOffset:]) == 0 {
		binary.LittleEndian.PutUint64(h[offMetadataOffset:], headerLen)
		binary.LittleEndian.PutUint64(h[offMetadataLength:], uint64(len(meta)))
	}
	out := append(h, meta...)
	return append(out, f.tiles...)
}

func (f *fakeFile) write(t *testing.T) (string, []byte) {
	t.Helper()
	data := f.bytes(t)
	path := filepath.Join(t.TempDir(), "rota-da-luz.pmtiles")
	if err := os.WriteFile(path, data, 0o600); err != nil {
		t.Fatal(err)
	}
	return path, data
}

func openFake(t *testing.T, f *fakeFile) (*Map, []byte) {
	t.Helper()
	path, data := f.write(t)
	m, err := Open(path)
	if err != nil {
		t.Fatalf("Open: %v", err)
	}
	t.Cleanup(func() { _ = m.Close() })
	return m, data
}

func TestOpen(t *testing.T) {
	m, data := openFake(t, newFakeFile())
	sum := sha256.Sum256(data)
	want := hex.EncodeToString(sum[:])
	if m.Bytes != int64(len(data)) || m.SHA256 != want || m.MinZoom != 8 || m.MaxZoom != 15 || m.Attribution != testAttribution {
		t.Errorf("mapa lido: %+v", m)
	}
	if m.ETag() != `"`+want[:16]+`"` {
		t.Errorf("ETag = %s", m.ETag())
	}

	info := m.Info()
	if *info != (route.PackageMap{URL: route.MapURL, Bytes: m.Bytes, SHA256: want, MinZoom: 8, MaxZoom: 15, Attribution: testAttribution}) {
		t.Errorf("Info = %+v", info)
	}
}

func TestOpenUncompressedMetadata(t *testing.T) {
	f := newFakeFile()
	f.compression = compressionNone
	if m, _ := openFake(t, f); m.Attribution != testAttribution {
		t.Errorf("atribuição = %q", m.Attribution)
	}
}

// TestContentReadsConcurrently confere que cada download tem a própria
// posição no arquivo.
func TestContentReadsConcurrently(t *testing.T) {
	m, data := openFake(t, newFakeFile())
	var wg sync.WaitGroup
	for range 8 {
		wg.Go(func() {
			got, err := io.ReadAll(m.Content())
			if err != nil || !bytes.Equal(got, data) {
				t.Errorf("download com %d bytes, erro %v", len(got), err)
			}
		})
	}
	wg.Wait()

	c := m.Content()
	if _, err := c.Seek(int64(len(data)-3), io.SeekStart); err != nil {
		t.Fatal(err)
	}
	if rest, _ := io.ReadAll(c); !bytes.Equal(rest, data[len(data)-3:]) {
		t.Errorf("depois do Seek: %v", rest)
	}
}

func TestOpenRefusesInvalidFiles(t *testing.T) {
	cases := []struct {
		name   string
		change func(f *fakeFile)
		want   string
	}{
		{"outra assinatura", func(f *fakeFile) { copy(f.header, "MBTiles") }, "assinatura"},
		{"versão 2", func(f *fakeFile) { f.header[len(magic)] = 2 }, "versão 2"},
		{"tiles PNG", func(f *fakeFile) { f.header[offTileType] = 2 }, "tipo de tile 2"},
		{"zooms trocados", func(f *fakeFile) { f.header[offMinZoom] = 16 }, "zoom mínimo"},
		{"metadados fora do arquivo", func(f *fakeFile) {
			binary.LittleEndian.PutUint64(f.header[offMetadataOffset:], 1<<20)
			binary.LittleEndian.PutUint64(f.header[offMetadataLength:], 10)
		}, "metadados fora"},
		{"metadados grandes demais", func(f *fakeFile) {
			binary.LittleEndian.PutUint64(f.header[offMetadataOffset:], headerLen)
			binary.LittleEndian.PutUint64(f.header[offMetadataLength:], maxMetadataBytes+1)
		}, "metadados fora"},
		{"metadados vazios", func(f *fakeFile) {
			binary.LittleEndian.PutUint64(f.header[offMetadataOffset:], headerLen)
		}, "metadados fora"},
		{"metadados com brotli", func(f *fakeFile) { f.compression = 3 }, "compressão 3"},
		{"metadados que não são JSON", func(f *fakeFile) { f.metadata = []byte("não") }, "não são JSON"},
		{"sem atribuição", func(f *fakeFile) { f.metadata = []byte(`{"name":"x","attribution":"  "}`) }, "sem attribution"},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			f := newFakeFile()
			c.change(f)
			path, _ := f.write(t)
			_, err := Open(path)
			if !errors.Is(err, ErrInvalid) || !strings.Contains(err.Error(), c.want) || !strings.Contains(err.Error(), path) {
				t.Errorf("Open: err = %v, quer %q", err, c.want)
			}
		})
	}
}

func TestOpenRefusesBrokenGzip(t *testing.T) {
	f := newFakeFile()
	f.compression = compressionNone
	data := f.bytes(t)
	data[offInternalComp] = compressionGzip
	path := filepath.Join(t.TempDir(), "mapa.pmtiles")
	if err := os.WriteFile(path, data, 0o600); err != nil {
		t.Fatal(err)
	}
	if _, err := Open(path); !errors.Is(err, ErrInvalid) || !strings.Contains(err.Error(), "gzip") {
		t.Errorf("gzip estragado: err = %v", err)
	}
}

func TestOpenRefusesShortAndMissingFiles(t *testing.T) {
	dir := t.TempDir()
	short := filepath.Join(dir, "curto.pmtiles")
	if err := os.WriteFile(short, []byte("PMTiles\x03"), 0o600); err != nil {
		t.Fatal(err)
	}
	if _, err := Open(short); !errors.Is(err, ErrInvalid) || !strings.Contains(err.Error(), "cabeçalho incompleto") {
		t.Errorf("arquivo curto: err = %v", err)
	}

	if _, err := Open(filepath.Join(dir, "nao-existe.pmtiles")); !errors.Is(err, os.ErrNotExist) {
		t.Errorf("arquivo que não existe: err = %v", err)
	}

	if _, err := Open(dir); !errors.Is(err, ErrInvalid) || !strings.Contains(err.Error(), "arquivo comum") {
		t.Errorf("pasta: err = %v", err)
	}
}
