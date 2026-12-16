# syntax=docker/dockerfile:1
FROM python:3.12-slim

WORKDIR /app

# Проект использует только стандартную библиотеку Python, установка пакетов не нужна.
COPY server.py /app/server.py
COPY web /app/web
COPY check_access.py /app/check_access.py

# server.py слушает только 127.0.0.1, а опубликованный порт контейнера приходит
# на его внешний адрес. Небольшой форвардер переносит трафик на локальный порт,
# поэтому server.py менять не требуется.
RUN cat > /opt/proxy.py <<'PY'
import socket
import threading

UPSTREAM = ("127.0.0.1", 8775)


def pump(src, dst):
    try:
        while True:
            chunk = src.recv(65536)
            if not chunk:
                break
            dst.sendall(chunk)
    except OSError:
        pass
    finally:
        try:
            dst.shutdown(socket.SHUT_WR)
        except OSError:
            pass


def handle(client):
    try:
        upstream = socket.create_connection(UPSTREAM, timeout=10)
    except OSError:
        client.close()
        return
    threading.Thread(target=pump, args=(client, upstream), daemon=True).start()
    pump(upstream, client)
    client.close()
    upstream.close()


def main():
    srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    srv.bind(("0.0.0.0", 8776))
    srv.listen(64)
    while True:
        client, _ = srv.accept()
        threading.Thread(target=handle, args=(client,), daemon=True).start()


main()
PY

EXPOSE 8776

# Сервер остаётся на 8775: он проверяет заголовок Host и ждёт 127.0.0.1:8775.
CMD ["sh", "-c", "python -u /opt/proxy.py & exec python -u /app/server.py --port 8775"]