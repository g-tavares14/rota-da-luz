"""Ensaio local de produção: de dentro de api/, python3 scripts/rehearse_health.py."""

import base64
import json
import os
import secrets
import signal
import socket
import subprocess
import tempfile
import time
from contextlib import contextmanager
from http.client import HTTPConnection
from pathlib import Path

API = Path(__file__).resolve().parents[1]
HOST = "127.0.0.1"


def port():
    with socket.socket() as sock:
        sock.bind((HOST, 0))
        return str(sock.getsockname()[1])


def build(lab):
    # O binário normal escuta em todas as interfaces. No ensaio só mudamos
    # o endereço, sem editar o checkout nem publicar portas na rede local.
    main = API / "cmd/api/main.go"
    source = main.read_text()
    bind = '":"+cfg.Port'
    if source.count(bind) != 1:
        raise RuntimeError("Revise o endereço da API antes de rodar o ensaio.")
    copy = lab / "main.go"
    copy.write_text(source.replace(bind, '"127.0.0.1:"+cfg.Port'))
    overlay = lab / "overlay.json"
    overlay.write_text(json.dumps({"Replace": {str(main): str(copy)}}))
    subprocess.run(["go", "build", "-overlay", overlay, "-o", lab / "api", "./cmd/api"],
                   cwd=API, check=True, timeout=180)


def init(lab, env):
    password = lab / "initdb.pw"
    password.write_text(env["PGPASSWORD"] + "\n")
    subprocess.run(["initdb", "-U", "admin", "-D", lab / "db", "--locale=C",
                    "--encoding=UTF8", "--auth=scram-sha-256", "--pwfile", password],
                   env=env, check=True, timeout=60, stdout=subprocess.DEVNULL)
    password.unlink()
    (lab / "db/pg_hba.conf").write_text("hostssl all all 127.0.0.1/32 scram-sha-256\n")
    subprocess.run(["openssl", "req", "-x509", "-nodes", "-newkey", "rsa:2048",
                    "-days", "1", "-subj", "/CN=localhost", "-addext", "subjectAltName=IP:" + HOST,
                    "-keyout", lab / "db/server.key", "-out", lab / "db/server.crt"],
                   env=env, check=True, timeout=30, stderr=subprocess.DEVNULL)


def pg(env, *args):
    subprocess.run(["pg_ctl", "-D", "db", "-l", "pg.log", "-w", "-t", "30", *args],
                   env=env, cwd=env["HOME"], check=True, stdout=subprocess.DEVNULL)


def start_db(env):
    pg(env, "-o", f"-k '' -h {HOST} -p {env['PGPORT']} -c ssl=on -c jit=off", "start")


def sql(env, statement):
    return subprocess.run(["psql", "-XqAt", "-v", "ON_ERROR_STOP=1", "-U", "admin", "-d", "postgres"],
                          input=statement, env=env, check=True, timeout=30, text=True, stdout=subprocess.PIPE).stdout


def check_db(env):
    # O administrador do ensaio usa outra conexão, que não conta nesta prova.
    if sql(env, """SELECT bool_and(ssl) FROM pg_stat_ssl JOIN pg_stat_activity USING (pid)
                   WHERE usename='app'""").strip() != "t":
        raise RuntimeError("Não foi possível confirmar o TLS da API no banco.")
    rows = sql(env, """SELECT version_id FROM goose_db_version
                       WHERE is_applied AND version_id > 0 ORDER BY version_id""")
    versions = sorted(int(p.name.split("_")[0]) for p in (API / "migrations").glob("*.sql"))
    if list(map(int, rows.splitlines())) != versions:
        raise RuntimeError("As versões no banco não correspondem às migrações.")
    print(f"PostGIS com TLS: {len(versions)} migrações conferidas.")


@contextmanager
def server(lab, env):
    with subprocess.Popen([lab / "api"], cwd=lab, env=env, stdout=subprocess.DEVNULL,
                          start_new_session=True) as proc:
        try:
            yield proc
        finally:
            proc.terminate()
            try:
                if proc.wait(timeout=15) != 0:
                    raise RuntimeError("A API saiu com erro.")
            except subprocess.TimeoutExpired:
                proc.kill()
                raise


def health(proc, api, status):
    state = "ok" if status == 200 else "error"
    deadline = time.monotonic() + 20
    while time.monotonic() < deadline:
        if proc.poll() is not None:
            raise RuntimeError("A API parou antes da checagem.")
        conn = HTTPConnection(HOST, int(api["PORT"]), timeout=4)
        try:
            conn.request("GET", "/health")
            res = conn.getresponse()
            if res.status == status and json.load(res) == {"status": state, "database": state}:
                print(f"GET /health: {status} ({state}).")
                return
        except OSError:
            pass  # A API ainda pode estar aplicando as migrações.
        finally:
            conn.close()
        time.sleep(0.1)
    raise RuntimeError(f"Não recebi a resposta esperada: {status} ({state}).")


def rehearse(lab):
    build(lab)
    # Nenhum endereço de banco, serviço ou segredo vem do ambiente do usuário.
    base = {k: os.environ[k] for k in ("PATH", "LD_LIBRARY_PATH") if k in os.environ}
    base.update(HOME=str(lab), PGHOST=HOST, PGPORT=port(), PGSSLMODE="verify-full",
                PGSSLROOTCERT=str(lab / "db/server.crt"), PGCONNECT_TIMEOUT="4")
    db = dict(base, PGPASSWORD=secrets.token_hex(24), APP_PASSWORD=secrets.token_hex(24))
    init(lab, db)
    try:
        start_db(db)
        sql(db, r"""\getenv pass APP_PASSWORD
            CREATE EXTENSION postgis;
            CREATE ROLE app LOGIN PASSWORD :'pass';
            GRANT CREATE ON SCHEMA public TO app;""")
        # O ensaio só pede /health. Mesmo com a configuração de produção,
        # SMTP e o proxy para o provedor de SMS apontam para o loopback.
        api = dict(base, APP_ENV="production", PORT=port(), PANEL_ORIGIN="https://painel.invalid",
                   DATABASE_URL="dbname=postgres user=app", PGPASSWORD=db["APP_PASSWORD"],
                   CPF_KEY=base64.b64encode(secrets.token_bytes(32)).decode(),
                   CODE_SECRET=secrets.token_hex(32), SMS_PROVIDER="zenvia",
                   ZENVIA_FROM="ensaio", ZENVIA_API_TOKEN=secrets.token_hex(24),
                   SMTP_HOST=HOST, SMTP_PORT="1", HTTPS_PROXY="http://127.0.0.1:1")
        with server(lab, api) as proc:
            health(proc, api, 200)
            check_db(db)
            pg(db, "-m", "fast", "stop")
            health(proc, api, 503)
            start_db(db)
            health(proc, api, 200)
            check_db(db)
        with server(lab, api) as proc:
            health(proc, api, 200)
            check_db(db)
    finally:
        if (lab / "db/postmaster.pid").exists():
            pg(db, "-m", "fast", "stop")


if __name__ == "__main__":
    if os.name != "posix" or os.getuid() == 0:
        raise SystemExit("Rode como usuário comum no Linux ou macOS.")
    os.umask(0o077)
    signal.signal(signal.SIGTERM, signal.default_int_handler)
    with tempfile.TemporaryDirectory(prefix="rota-health-") as folder:
        rehearse(Path(folder).resolve())
    print("Ensaio concluído: recuperação do banco e reinício da API com SIGTERM.")
