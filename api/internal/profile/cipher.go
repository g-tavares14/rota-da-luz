package profile

import (
	"crypto/aes"
	"crypto/cipher"
	"crypto/rand"
	"errors"
	"fmt"
	"uuid"
)

// KeySize é o tamanho da chave dos CPFs: 32 bytes, para o AES-256.
const KeySize = 32

// keyVersion é o primeiro byte de cada CPF cifrado. Ele diz qual chave foi
// usada, para dar para trocar de chave depois sem perder o que já está
// guardado.
const keyVersion = 1

// errCannotDecrypt é um CPF guardado que não abre: a CPF_KEY mudou, o valor
// foi alterado ou veio da linha de outra conta.
var errCannotDecrypt = errors.New("profile: o CPF guardado não abre com a CPF_KEY e a conta")

// CPFCipher cifra os CPFs antes de irem para o banco (seção 2.2).
type CPFCipher struct {
	aead cipher.AEAD
}

// NewCPFCipher cria a cifra AES-256-GCM com a chave da configuração.
func NewCPFCipher(key [KeySize]byte) (*CPFCipher, error) {
	block, err := aes.NewCipher(key[:])
	if err != nil {
		return nil, fmt.Errorf("profile: chave dos CPFs: %w", err)
	}
	aead, err := cipher.NewGCM(block)
	if err != nil {
		return nil, fmt.Errorf("profile: cifra dos CPFs: %w", err)
	}
	return &CPFCipher{aead: aead}, nil
}

// Encrypt cifra o CPF da conta. O resultado é a versão da chave, um nonce de
// 12 bytes sorteado agora e o texto cifrado. O id da conta entra como dado
// associado: o resultado não abre se for copiado para a linha de outra conta.
func (c *CPFCipher) Encrypt(accountID uuid.UUID, cpf string) []byte {
	nonce := make([]byte, c.aead.NonceSize())
	// crypto/rand.Read nunca falha: se o sistema não tiver aleatoriedade, o
	// programa para.
	_, _ = rand.Read(nonce)
	header := append([]byte{keyVersion}, nonce...)
	return c.aead.Seal(header, nonce, []byte(cpf), accountID[:])
}

// Decrypt abre o CPF que Encrypt cifrou para a mesma conta.
func (c *CPFCipher) Decrypt(accountID uuid.UUID, encrypted []byte) (string, error) {
	textStart := 1 + c.aead.NonceSize()
	if len(encrypted) < textStart || encrypted[0] != keyVersion {
		return "", errCannotDecrypt
	}
	cpf, err := c.aead.Open(nil, encrypted[1:textStart], encrypted[textStart:], accountID[:])
	if err != nil {
		return "", errCannotDecrypt
	}
	return string(cpf), nil
}
