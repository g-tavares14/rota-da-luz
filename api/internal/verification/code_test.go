package verification

import (
	"bytes"
	"testing"
	"uuid"
)

func TestGenerateCode(t *testing.T) {
	seen := map[string]bool{}
	for range 200 {
		code, err := GenerateCode()
		if err != nil {
			t.Fatalf("erro inesperado: %v", err)
		}
		if len(code) != 6 {
			t.Fatalf("código %q não tem 6 números", code)
		}
		for _, r := range code {
			if r < '0' || r > '9' {
				t.Fatalf("código %q tem algo que não é número", code)
			}
		}
		seen[code] = true
	}
	// Com 1 milhão de possibilidades, 200 sorteios quase nunca repetem.
	if len(seen) < 190 {
		t.Errorf("só %d códigos diferentes em 200 sorteios", len(seen))
	}
}

func TestHasher(t *testing.T) {
	h := NewHasher([]byte("chave"))
	id := uuid.MustParse("0b8e7c1e-4d3a-4f6b-9a2c-1d2e3f4a5b6c")
	other := uuid.MustParse("1c9f8d2f-5e4b-4a7c-8b3d-2e3f4a5b6c7d")

	hash := h.Hash(id, "123456")

	if len(hash) != 32 {
		t.Errorf("hash com %d bytes, esperado 32", len(hash))
	}
	if !h.Check(hash, id, "123456") {
		t.Error("o código certo não conferiu")
	}
	if h.Check(hash, id, "123457") {
		t.Error("um código errado conferiu")
	}
	if bytes.Equal(hash, h.Hash(other, "123456")) {
		t.Error("o mesmo código em verificações diferentes deu o mesmo hash")
	}
	if bytes.Equal(hash, NewHasher([]byte("outra")).Hash(id, "123456")) {
		t.Error("chaves diferentes deram o mesmo hash")
	}
}
