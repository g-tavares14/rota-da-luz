// Package routemap abre o arquivo do mapa offline da rota, um PMTiles v3 com
// tiles vetoriais, e guarda o que a API precisa para servi-lo e anunciá-lo no
// pacote offline (docs/mapa-offline/README.md, seções 2 e 4).
package routemap

import (
	"bytes"
	"compress/gzip"
	"crypto/sha256"
	"encoding/binary"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"strings"

	"github.com/g-tavares14/rota-da-luz/api/internal/route"
)

// Cabeçalho do PMTiles v3: os primeiros 127 bytes do arquivo
// (https://github.com/protomaps/PMTiles/blob/main/spec/v3/spec.md).
const (
	headerLen         = 127
	magic             = "PMTiles"
	specVersion       = 3
	offMetadataOffset = 24
	offMetadataLength = 32
	offInternalComp   = 97
	offTileType       = 99
	offMinZoom        = 100
	offMaxZoom        = 101
)

// Valores do cabeçalho usados aqui.
const (
	compressionNone = 1
	compressionGzip = 2
	tileTypeMVT     = 1
)

// maxMetadataBytes limita os metadados lidos: os do mapa da rota têm poucos
// KB (a lista de camadas e atributos). Um valor enorme no cabeçalho é
// arquivo estragado, não motivo para alocar gigabytes.
const maxMetadataBytes = 1 << 20

// etagDigestLen é quantos caracteres hexadecimais do SHA-256 vão no ETag:
// 64 bits.
const etagDigestLen = 16

// ErrInvalid é a causa de todo erro de arquivo que não serve como mapa.
var ErrInvalid = errors.New("routemap: arquivo não é um mapa PMTiles v3 com tiles vetoriais")

// Map é o arquivo do mapa aberto. Fica aberto enquanto a API roda e é lido
// por vários downloads ao mesmo tempo (ReadAt não mexe na posição).
type Map struct {
	// Path é o caminho do arquivo, para o log.
	Path string
	// Bytes é o tamanho do arquivo.
	Bytes int64
	// SHA256 é o resumo do arquivo inteiro, em 64 caracteres hexadecimais.
	SHA256 string
	// MinZoom e MaxZoom vêm do cabeçalho.
	MinZoom int
	MaxZoom int
	// Attribution vem dos metadados; o app mostra no canto do mapa (ODbL).
	Attribution string

	file *os.File
}

// Open abre o mapa em path, confere o cabeçalho, lê a atribuição dos
// metadados e calcula o SHA-256. Arquivo que não é PMTiles v3 com tiles MVT,
// ou sem atribuição, é recusado com um erro que envolve ErrInvalid.
func Open(path string) (*Map, error) {
	f, err := os.Open(path) //nolint:gosec // o caminho vem da configuração da API, não de quem pede
	if err != nil {
		return nil, fmt.Errorf("routemap: abrir o mapa: %w", err)
	}
	m, err := read(f)
	if err != nil {
		_ = f.Close()
		return nil, fmt.Errorf("%s: %w", path, err)
	}
	m.Path = path
	m.file = f
	return m, nil
}

// read lê o cabeçalho, os metadados e o resumo de f.
func read(f *os.File) (*Map, error) {
	info, err := f.Stat()
	if err != nil {
		return nil, fmt.Errorf("routemap: ler o tamanho: %w", err)
	}
	if !info.Mode().IsRegular() {
		return nil, fmt.Errorf("%w: não é um arquivo comum", ErrInvalid)
	}
	size := info.Size()

	header := make([]byte, headerLen)
	if _, err := f.ReadAt(header, 0); err != nil {
		return nil, fmt.Errorf("%w: cabeçalho incompleto (%d bytes no arquivo)", ErrInvalid, size)
	}
	if string(header[:len(magic)]) != magic {
		return nil, fmt.Errorf("%w: assinatura diferente de %q", ErrInvalid, magic)
	}
	if v := header[len(magic)]; v != specVersion {
		return nil, fmt.Errorf("%w: versão %d", ErrInvalid, v)
	}
	if t := header[offTileType]; t != tileTypeMVT {
		return nil, fmt.Errorf("%w: tipo de tile %d, esperado %d (MVT)", ErrInvalid, t, tileTypeMVT)
	}
	minZoom, maxZoom := int(header[offMinZoom]), int(header[offMaxZoom])
	if minZoom > maxZoom {
		return nil, fmt.Errorf("%w: zoom mínimo %d maior que o máximo %d", ErrInvalid, minZoom, maxZoom)
	}

	attribution, err := readAttribution(f, header, size)
	if err != nil {
		return nil, err
	}

	sum := sha256.New()
	if _, err := io.Copy(sum, io.NewSectionReader(f, 0, size)); err != nil {
		return nil, fmt.Errorf("routemap: calcular o SHA-256: %w", err)
	}
	return &Map{
		Bytes:       size,
		SHA256:      hex.EncodeToString(sum.Sum(nil)),
		MinZoom:     minZoom,
		MaxZoom:     maxZoom,
		Attribution: attribution,
	}, nil
}

// readAttribution lê os metadados JSON (sem compressão ou com gzip) e
// devolve o campo attribution, que não pode faltar.
func readAttribution(f io.ReaderAt, header []byte, size int64) (string, error) {
	offset := binary.LittleEndian.Uint64(header[offMetadataOffset:])
	length := binary.LittleEndian.Uint64(header[offMetadataLength:])
	if length == 0 || length > maxMetadataBytes || offset > uint64(size) || length > uint64(size)-offset { //nolint:gosec // size vem do Stat e nunca é negativo
		return "", fmt.Errorf("%w: metadados fora do arquivo", ErrInvalid)
	}
	raw := make([]byte, length)
	if _, err := f.ReadAt(raw, int64(offset)); err != nil { //nolint:gosec // offset < size, conferido acima
		return "", fmt.Errorf("routemap: ler os metadados: %w", err)
	}

	switch c := header[offInternalComp]; c {
	case compressionNone:
	case compressionGzip:
		zr, err := gzip.NewReader(bytes.NewReader(raw))
		if err != nil {
			return "", fmt.Errorf("%w: metadados com gzip estragado: %w", ErrInvalid, err)
		}
		raw, err = io.ReadAll(io.LimitReader(zr, maxMetadataBytes+1))
		if err != nil {
			return "", fmt.Errorf("%w: metadados com gzip estragado: %w", ErrInvalid, err)
		}
		if len(raw) > maxMetadataBytes {
			return "", fmt.Errorf("%w: metadados maiores que %d bytes", ErrInvalid, maxMetadataBytes)
		}
	default:
		return "", fmt.Errorf("%w: compressão %d nos metadados (aceitas: nenhuma ou gzip)", ErrInvalid, c)
	}

	var meta struct {
		Attribution string `json:"attribution"`
	}
	if err := json.Unmarshal(raw, &meta); err != nil {
		return "", fmt.Errorf("%w: metadados não são JSON: %w", ErrInvalid, err)
	}
	attribution := strings.TrimSpace(meta.Attribution)
	if attribution == "" {
		// A licença do OpenStreetMap (ODbL) pede o crédito no mapa.
		return "", fmt.Errorf("%w: metadados sem attribution", ErrInvalid)
	}
	return attribution, nil
}

// ETag é o ETag forte do arquivo: "<16 primeiros hex do SHA-256>". Forte
// porque o arquivo sai sempre com os mesmos bytes, sem gzip por cima.
func (m *Map) ETag() string {
	return `"` + m.SHA256[:etagDigestLen] + `"`
}

// Content devolve um leitor do arquivo inteiro só para um download. Cada
// chamada tem a própria posição, então vários downloads correm juntos.
func (m *Map) Content() io.ReadSeeker {
	return io.NewSectionReader(m.file, 0, m.Bytes)
}

// Info é o que o pacote offline anuncia sobre o mapa (seção 5).
func (m *Map) Info() *route.PackageMap {
	return &route.PackageMap{
		URL:         route.MapURL,
		Bytes:       m.Bytes,
		SHA256:      m.SHA256,
		MinZoom:     m.MinZoom,
		MaxZoom:     m.MaxZoom,
		Attribution: m.Attribution,
	}
}

// Close fecha o arquivo.
func (m *Map) Close() error {
	return m.file.Close()
}
