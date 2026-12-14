import plistlib
import shutil
import tempfile
import unittest
from pathlib import Path

from conferir_distribuicao import APP, conferir_android, conferir_ios


class Distribuicao(unittest.TestCase):
    def test_manifestos_do_app(self):
        conferir_android(APP / "android/app/src/main")
        conferir_ios(APP / "ios/Runner/Info.plist")

    def test_regressoes_android(self):
        with tempfile.TemporaryDirectory() as pasta:
            base = Path(pasta)
            origem = APP / "android/app/src/main"
            (base / "res/xml").mkdir(parents=True)
            manifesto = "AndroidManifest.xml"
            regras = "res/xml/data_extraction_rules.xml"
            for arquivo in (manifesto, regras):
                shutil.copyfile(origem / arquivo, base / arquivo)
            for arquivo, antes, depois, erro in [
                (manifesto, "permission.INTERNET", "permission.OUTRA", "INTERNET"),
                (manifesto, 'allowBackup="false"', 'allowBackup="true"', "allowBackup"),
                (manifesto, 'android:usesCleartextTraffic="false"', "", "usesCleartextTraffic"),
                (regras, 'domain="database"', 'domain="cache"', "cloud-backup"),
                (regras, "device-transfer", "faltando", "device-transfer"),
            ]:
                with self.subTest(erro=erro):
                    alvo = base / arquivo
                    original = alvo.read_text()
                    alvo.write_text(original.replace(antes, depois))
                    with self.assertRaisesRegex(SystemExit, erro):
                        conferir_android(base)
                    alvo.write_text(original)

    def test_regressoes_ios(self):
        with tempfile.TemporaryDirectory() as pasta:
            arquivo = Path(pasta) / "Info.plist"
            info = plistlib.loads((APP / "ios/Runner/Info.plist").read_bytes())
            for chave, valor, erro in [
                ("NSLocationWhenInUseUsageDescription", " ", "NSLocationWhenInUse"),
                ("NSCameraUsageDescription", False, "NSCamera"),
                ("NSAppTransportSecurity", {"NSAllowsArbitraryLoads": True}, "rede"),
            ]:
                with self.subTest(chave=chave):
                    arquivo.write_bytes(plistlib.dumps({**info, chave: valor}))
                    with self.assertRaisesRegex(SystemExit, erro):
                        conferir_ios(arquivo)
