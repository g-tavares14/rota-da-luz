#!/usr/bin/env python3
"""Confere o formato do registro de decisões em docs/decisoes/.

Cada decisão (NNNN-assunto.md) precisa ter o título com o número, os campos
Estado, Data, Vale para e Origem, e as seções Contexto, Decisão,
Consequências e Como conferir. O índice (README.md) precisa listar todas, com
o mesmo estado e a mesma data.

Só usa a biblioteca padrão. Roda no CI (.github/workflows/decisoes.yml) e à
mão, da raiz do repositório:
    python3 .github/scripts/checar_registro.py
Saída 0 = tudo certo; 1 = algum problema (listado na saída).
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

PASTA = Path(__file__).resolve().parents[2] / "docs" / "decisoes"
NOME = re.compile(r"^(\d{4})-[a-z0-9]+(?:-[a-z0-9]+)*\.md$")
CAMPOS = ("Estado", "Data", "Vale para", "Origem")
SECOES = ("Contexto", "Decisão", "Consequências", "Como conferir")
ESTADO = re.compile(r"^(proposta|aceita|abandonada|substituída por \d{4})$")
DATA = re.compile(r"^\d{4}-\d{2}-\d{2}$")
LINK = re.compile(r"\]\(([^)]+)\)")


def ler_decisao(arquivo: Path, problemas: list[str]) -> dict[str, str] | None:
    numero = arquivo.name[:4]
    texto = arquivo.read_text(encoding="utf-8")
    linhas = texto.splitlines()

    if not linhas or not re.match(rf"^# {numero}\. \S", linhas[0]):
        problemas.append(f"{arquivo.name}: a primeira linha deve ser '# {numero}. Título'")

    campos: dict[str, str] = {}
    for linha in linhas:
        achou = re.match(r"^- \*\*([^*]+):\*\* (.+)$", linha)
        if achou:
            campos[achou.group(1)] = achou.group(2).strip()
    for campo in CAMPOS:
        if campo not in campos:
            problemas.append(f"{arquivo.name}: falta o campo '- **{campo}:** ...'")

    estado = campos.get("Estado", "")
    if estado and not ESTADO.match(estado):
        problemas.append(
            f"{arquivo.name}: estado '{estado}' inválido "
            "(proposta, aceita, abandonada ou 'substituída por NNNN')"
        )
    substituta = re.match(r"^substituída por (\d{4})$", estado)
    if substituta and not list(PASTA.glob(f"{substituta.group(1)}-*.md")):
        problemas.append(f"{arquivo.name}: a decisão {substituta.group(1)} que a substitui não existe")

    data = campos.get("Data", "")
    if data and not DATA.match(data):
        problemas.append(f"{arquivo.name}: data '{data}' fora do formato AAAA-MM-DD")

    titulos = [linha[3:].strip() for linha in linhas if linha.startswith("## ")]
    if [t for t in titulos if t in SECOES] != list(SECOES):
        problemas.append(
            f"{arquivo.name}: as seções devem ser, nesta ordem: " + ", ".join(SECOES)
        )

    if any(campo not in campos for campo in ("Estado", "Data")):
        return None
    return {"estado": estado, "data": data}


def main() -> int:
    if not PASTA.is_dir():
        print(f"Pasta {PASTA} não encontrada.")
        return 1

    problemas: list[str] = []
    decisoes: dict[str, dict[str, str]] = {}
    arquivos: dict[str, str] = {}

    for arquivo in sorted(PASTA.glob("*.md")):
        if arquivo.name in ("README.md", "modelo.md"):
            continue
        if not NOME.match(arquivo.name):
            problemas.append(f"{arquivo.name}: o nome deve ser NNNN-assunto.md, em minúsculas e sem acento")
            continue
        numero = arquivo.name[:4]
        if numero in arquivos:
            problemas.append(f"{arquivo.name}: o número {numero} já é de {arquivos[numero]}")
            continue
        arquivos[numero] = arquivo.name
        lida = ler_decisao(arquivo, problemas)
        if lida:
            decisoes[numero] = lida

    numeros = sorted(arquivos)
    esperados = [f"{n:04d}" for n in range(1, len(numeros) + 1)]
    if numeros != esperados:
        faltam = sorted(set(esperados) - set(numeros))
        problemas.append("a numeração deve ser seguida a partir de 0001; faltam: " + ", ".join(faltam))

    indice: dict[str, tuple[str, str, str]] = {}
    for linha in (PASTA / "README.md").read_text(encoding="utf-8").splitlines():
        # Linha da tabela do índice: | 0001 | [Título](arquivo.md) | estado | data |
        colunas = [coluna.strip() for coluna in linha.strip().strip("|").split("|")]
        if len(colunas) != 4 or not re.fullmatch(r"\d{4}", colunas[0]):
            continue
        link = LINK.search(colunas[1])
        indice[colunas[0]] = (link.group(1) if link else "", colunas[2], colunas[3])

    for numero, nome in arquivos.items():
        if numero not in indice:
            problemas.append(f"README.md: falta a linha da decisão {numero} no índice")
            continue
        link, estado, data = indice[numero]
        if link != nome:
            problemas.append(f"README.md: a linha {numero} aponta para {link}, mas o arquivo é {nome}")
        lida = decisoes.get(numero)
        if lida and lida["estado"] != estado:
            problemas.append(f"README.md: a linha {numero} diz '{estado}', o arquivo diz '{lida['estado']}'")
        if lida and lida["data"] != data:
            problemas.append(f"README.md: a linha {numero} diz {data}, o arquivo diz {lida['data']}")
    for numero in sorted(set(indice) - set(arquivos)):
        problemas.append(f"README.md: o índice lista a decisão {numero}, que não tem arquivo")

    if problemas:
        print("Problemas no registro de decisões (docs/decisoes/):")
        for problema in problemas:
            print(f"  - {problema}")
        return 1

    print(f"Registro de decisões em dia: {len(arquivos)} decisões.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
