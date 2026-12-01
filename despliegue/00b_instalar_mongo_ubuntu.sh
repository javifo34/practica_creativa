#!/usr/bin/env bash
# Instala MongoDB 7.0 (mongod + mongosh + mongoimport) desde el repo oficial. Solo para TU Ubuntu/WSL (pide sudo).
# En los PCs del laboratorio Mongo ya está instalado: no hace falta.
set -euo pipefail
sudo apt-get update
sudo apt-get install -y gnupg curl
curl -fsSL https://www.mongodb.org/static/pgp/server-7.0.asc | sudo gpg -o /usr/share/keyrings/mongodb-server-7.0.gpg --dearmor --yes
CODENAME=$(. /etc/os-release && echo "$VERSION_CODENAME")
# MongoDB 7.0 publica paquetes para jammy (22.04); en noble (24.04) usamos los de jammy si no existen.
curl -fsI "https://repo.mongodb.org/apt/ubuntu/dists/${CODENAME}/mongodb-org/7.0/Release" >/dev/null 2>&1 || CODENAME=jammy
echo "deb [ arch=amd64,arm64 signed-by=/usr/share/keyrings/mongodb-server-7.0.gpg ] https://repo.mongodb.org/apt/ubuntu ${CODENAME}/mongodb-org/7.0 multiverse" \
  | sudo tee /etc/apt/sources.list.d/mongodb-org-7.0.list
sudo apt-get update
sudo apt-get install -y mongodb-org
mongod --version | head -1
echo "MongoDB instalado. No hace falta arrancarlo como servicio: arrancar.sh lo lanza con --dbpath ./data_mongo"
