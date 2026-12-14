"""Ensaio local sem assinatura: manifestos e código Dart para Android ARM64."""

import argparse
import base64
from pathlib import Path
import plistlib
import shutil
import subprocess
import tempfile
from xml.etree import ElementTree

APP = Path(__file__).resolve().parents[1]
ANDROID = "{http://schemas.android.com/apk/res/android}"
ENDERECO = b"https://api.invalid"


def exigir(condicao, mensagem):
    if not condicao:
        raise SystemExit(mensagem)


def conferir_android(pasta):
    manifesto = ElementTree.parse(pasta / "AndroidManifest.xml")
    permissoes = {p.get(ANDROID + "name") for p in manifesto.findall("uses-permission")}
    for nome in ("INTERNET", "ACCESS_COARSE_LOCATION", "ACCESS_FINE_LOCATION",
                 "ACCESS_BACKGROUND_LOCATION", "RECEIVE_BOOT_COMPLETED", "CAMERA"):
        exigir("android.permission." + nome in permissoes, f"Android: falta {nome}.")
    app = manifesto.find("application")
    exigir(app is not None, "Android: não há application.")
    for chave, valor in (("allowBackup", "false"), ("usesCleartextTraffic", "false"),
                         ("dataExtractionRules", "@xml/data_extraction_rules")):
        exigir(app.get(ANDROID + chave) == valor, f"Android: confira {chave}.")
    exigir(app.get(ANDROID + "networkSecurityConfig") is None,
           "Android: revisar a política de rede personalizada antes de distribuir.")
    regras = ElementTree.parse(pasta / "res/xml/data_extraction_rules.xml")
    for canal in ("cloud-backup", "device-transfer"):
        excluidos = {e.get("domain") for e in regras.findall(canal + "/exclude")
                     if e.get("path") == "."}
        exigir({"root", "file", "database", "sharedpref", "external"} <= excluidos,
               f"Android: exclusões incompletas em {canal}.")


def conferir_ios(arquivo):
    with arquivo.open("rb") as entrada:
        info = plistlib.load(entrada)
    for chave in ("NSCameraUsageDescription", "NSLocationWhenInUseUsageDescription",
                  "NSLocationAlwaysAndWhenInUseUsageDescription"):
        uso = info.get(chave)
        exigir(isinstance(uso, str) and uso.strip(), f"iOS: falta a explicação de {chave}.")
    exigir(not info.get("NSAppTransportSecurity"),
           "iOS: revisar exceções de rede antes de distribuir.")


def compilar(pasta):
    # Não invoca Gradle, Xcode, assinatura ou instalação no aparelho.
    for nome in ("pubspec.yaml", "pubspec.lock"):
        shutil.copyfile(APP / nome, pasta / nome)
    for nome in ("lib", "assets"):
        shutil.copytree(APP / nome, pasta / nome)
    subprocess.run(["flutter", "pub", "get", "--offline", "--enforce-lockfile"],
                   cwd=pasta, check=True, timeout=120)
    definicao = base64.b64encode(b"API_URL=" + ENDERECO).decode()
    subprocess.run([
        "flutter", "assemble", "--output=build/ensaio",
        "-dTargetPlatform=android-arm64", "-dBuildMode=release", "-dTargetFile=lib/main.dart",
        "-dDartDefines=" + definicao, "aot_elf_release",
    ], cwd=pasta, check=True, timeout=300)
    arquivos = list(pasta.glob(".dart_tool/flutter_build/*/app.so"))
    exigir(len(arquivos) == 1, "Flutter não indicou um único app.so.")
    dados = arquivos[0].read_bytes()
    # ELF64, little-endian, e_machine = EM_AARCH64 (183).
    exigir(dados.startswith(b"\x7fELF\x02\x01") and dados[18:20] == b"\xb7\x00",
           "O código compilado não é ARM64.")
    exigir(ENDERECO in dados, "A URL HTTPS de ensaio não aparece no código compilado.")
    print(f"Dart release ARM64: {len(dados)} bytes. Não é um APK ou AAB.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--so-manifestos", action="store_true",
                        help="dispensa o Flutter e verifica só os arquivos de origem")
    opcoes = parser.parse_args()
    conferir_android(APP / "android/app/src/main")
    conferir_ios(APP / "ios/Runner/Info.plist")
    print("Android e iOS: declarações de permissões e rede conferidas na origem.", flush=True)
    if not opcoes.so_manifestos:
        with tempfile.TemporaryDirectory(prefix='rota-arm64-') as pasta:
            compilar(Path(pasta))
    print("Ainda falta conferir os pacotes nativos, assinatura, instalação e aparelhos.")
