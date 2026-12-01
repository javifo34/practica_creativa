#!/usr/bin/env bash
# Instala (sin sudo) Java 17, Spark 4.1.1, Kafka 2.13-4.2.0, sbt y el venv de Python en ~/bdfi-tools.
# Si algo ya está instalado, lo salta. Se ejecuta UNA vez (la víspera), con internet.
set -euo pipefail
cd "$(dirname "$0")/.."
BDFI_TOOLS="${BDFI_TOOLS:-$HOME/bdfi-tools}"
mkdir -p "$BDFI_TOOLS"
cd "$BDFI_TOOLS"

descarga() {  # url fichero
  [ -s "$2" ] || { echo ">> Descargando $2 ..."; curl -fL --retry 3 -o "$2.part" "$1" && mv "$2.part" "$2"; }
}

# --- Java 17 -----------------------------------------------------------------
if java -version 2>&1 | grep -q 'version "17'; then
  echo "OK  Java 17 ya instalado en el sistema"
elif [ ! -d jdk-17 ]; then
  descarga "https://github.com/adoptium/temurin17-binaries/releases/download/jdk-17.0.13%2B11/OpenJDK17U-jdk_x64_linux_hotspot_17.0.13_11.tar.gz" jdk17.tgz
  mkdir -p jdk-17 && tar xzf jdk17.tgz -C jdk-17 --strip-components=1
  echo "OK  Java 17 -> $BDFI_TOOLS/jdk-17"
fi

# --- Spark 4.1.1 -------------------------------------------------------------
if [ ! -d spark-4.1.1-bin-hadoop3 ]; then
  descarga "https://archive.apache.org/dist/spark/spark-4.1.1/spark-4.1.1-bin-hadoop3.tgz" spark-4.1.1.tgz
  tar xzf spark-4.1.1.tgz
fi
echo "OK  Spark 4.1.1"

# --- Kafka 2.13-4.2.0 --------------------------------------------------------
if [ ! -d kafka_2.13-4.2.0 ]; then
  descarga "https://archive.apache.org/dist/kafka/4.2.0/kafka_2.13-4.2.0.tgz" kafka_2.13-4.2.0.tgz
  tar xzf kafka_2.13-4.2.0.tgz
fi
echo "OK  Kafka 2.13-4.2.0"

# --- sbt ---------------------------------------------------------------------
if [ ! -d sbt ]; then
  descarga "https://github.com/sbt/sbt/releases/download/v1.10.11/sbt-1.10.11.tgz" sbt.tgz
  tar xzf sbt.tgz
fi
echo "OK  sbt 1.10.11"

# --- Python venv (Python 3.10, 3.11 o 3.12; con 3.13 falla pyelasticsearch) ---
PY=""
for c in python3.12 python3.11 python3.10 python3; do
  if command -v "$c" >/dev/null 2>&1; then
    v=$("$c" -c 'import sys; print("%d%02d" % sys.version_info[:2])')
    if [ "$v" -ge 310 ] && [ "$v" -le 312 ]; then PY="$c"; break; fi
  fi
done
if [ -z "$PY" ]; then
  echo "ERROR: hace falta Python 3.10, 3.11 o 3.12 (Spark 4.1 no admite <3.10 y pyelasticsearch falla con 3.13)."
  echo "       En Ubuntu: sudo apt install python3.12 python3.12-venv   (o usa conda)"
  exit 1
fi
if [ ! -x venv/bin/python ]; then
  "$PY" -m venv venv || { echo "ERROR creando el venv. En Ubuntu: sudo apt install python3-venv (o ${PY}-venv)"; exit 1; }
fi
venv/bin/pip install -q --upgrade pip
venv/bin/pip install -q -r "$OLDPWD/requirements.txt"
echo "OK  venv Python ($("$PY" --version)) -> $BDFI_TOOLS/venv"

# --- MongoDB -----------------------------------------------------------------
if command -v mongod >/dev/null 2>&1; then
  echo "OK  mongod encontrado: $(mongod --version | head -1)"
  command -v mongoimport >/dev/null || echo "AVISO: falta mongoimport (paquete mongodb-database-tools)"
  command -v mongosh >/dev/null || echo "AVISO: falta mongosh"
elif command -v docker >/dev/null 2>&1; then
  echo "OK  No hay mongod, pero hay docker: arrancar.sh usará el contenedor mongo:7.0.17"
else
  echo "AVISO: no hay MongoDB. En tu Ubuntu ejecuta: bash despliegue/00b_instalar_mongo_ubuntu.sh (pide sudo)"
fi

echo
echo "Instalación terminada. Siguiente paso:  bash despliegue/01_preparar.sh"
