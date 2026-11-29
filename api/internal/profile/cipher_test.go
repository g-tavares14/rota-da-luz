package profile

import (
	"bytes"
	"testing"
	"uuid"
)

const testCPF = "52998224725"

func newTestCipher(t *testing.T, firstByte byte) *CPFCipher {
	t.Helper()
	c, err := NewCPFCipher([KeySize]byte{firstByte})
	if err != nil {
		t.Fatalf("NewCPFCipher: %v", err)
	}
	return c
}

func TestCPFCipher(t *testing.T) {
	c := newTestCipher(t, 1)
	account := uuid.NewV4()

	encrypted := c.Encrypt(account, testCPF)
	// Versão da chave, nonce de 12 bytes, 11 números e 16 bytes de
	// autenticação: o tamanho que a tabela profiles confere.
	if want := 1 + 12 + cpfLength + 16; len(encrypted) != want {
		t.Errorf("cifrado com %d bytes, esperado %d", len(encrypted), want)
	}
	if encrypted[0] != keyVersion {
		t.Errorf("primeiro byte = %d, esperado a versão da chave (%d)", encrypted[0], keyVersion)
	}
	if bytes.Contains(encrypted, []byte(testCPF)) {
		t.Error("o CPF aparece em texto no valor cifrado")
	}

	got, err := c.Decrypt(account, encrypted)
	if err != nil {
		t.Fatalf("Decrypt: %v", err)
	}
	if got != testCPF {
		t.Errorf("CPF = %q, esperado %q", got, testCPF)
	}
}

func TestCPFCipherDrawsNonce(t *testing.T) {
	// O mesmo CPF da mesma conta nunca dá o mesmo valor: quem vê a coluna
	// não descobre CPFs iguais.
	c := newTestCipher(t, 1)
	account := uuid.NewV4()
	if bytes.Equal(c.Encrypt(account, testCPF), c.Encrypt(account, testCPF)) {
		t.Error("duas gravações do mesmo CPF saíram iguais")
	}
}

func TestCPFCipherRejects(t *testing.T) {
	c := newTestCipher(t, 1)
	account := uuid.NewV4()
	encrypted := c.Encrypt(account, testCPF)

	otherVersion := bytes.Clone(encrypted)
	otherVersion[0]++
	tampered := bytes.Clone(encrypted)
	tampered[len(tampered)-1] ^= 1

	for _, tc := range []struct {
		name      string
		cipher    *CPFCipher
		account   uuid.UUID
		encrypted []byte
	}{
		{"outra conta", c, uuid.NewV4(), encrypted},
		{"outra chave", newTestCipher(t, 2), account, encrypted},
		{"outra versão da chave", c, account, otherVersion},
		{"valor alterado", c, account, tampered},
		{"só a versão", c, account, encrypted[:1]},
		{"nonce cortado", c, account, encrypted[:12]},
		{"sem o texto cifrado", c, account, encrypted[:13]},
		{"vazio", c, account, nil},
	} {
		t.Run(tc.name, func(t *testing.T) {
			if got, err := tc.cipher.Decrypt(tc.account, tc.encrypted); err == nil || got != "" {
				t.Errorf("Decrypt = %q, %v; esperado erro", got, err)
			}
		})
	}
}
