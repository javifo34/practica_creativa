#!/usr/bin/env bash
# Arranca TODO el despliegue básico: MongoDB, Kafka (+topic), distancias, job Spark y Flask.
# Logs en ./logs/. Para parar: bash despliegue/parar.sh
set -uo pipefail
source "$(dirname "$0")/env.sh"
cd "$PROJECT_HOME"

puerto_abierto() { (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null; }
esperar_puerto() { for _ in $(seq 1 "${2:-60}"); do puerto_abierto "$1" && return 0; sleep 1; done; return 1; }
MONGO_MODE=local

echo "== 1/5 MongoDB (27017)"
if puerto_abierto 27017; then
  echo "   ya estaba arrancado"
  docker ps --format '{{.Names}}' 2>/dev/null | grep -qx mongo && MONGO_MODE=docker
elif command -v mongod >/dev/null 2>&1; then
  mkdir -p data_mongo
  mongod --port 27017 --dbpath ./data_mongo --oplogSize 50 --fork --logpath "$BDFI_LOGS/mongod.log" >/dev/null \
    || { echo "ERROR arrancando mongod, mira $BDFI_LOGS/mongod.log"; exit 1; }
elif command -v docker >/dev/null 2>&1; then
  MONGO_MODE=docker
  docker start mongo >/dev/null 2>&1 || docker run --name mongo -d -p 27017:27017 mongo:7.0.17 >/dev/null
else
  echo "ERROR: no hay MongoDB (ni mongod ni docker)"; exit 1
fi
esperar_puerto 27017 60 && echo "   OK" || { echo "ERROR: Mongo no responde"; exit 1; }

echo "== 2/5 Distancias en Mongo (import_distances.sh)"
mongo_eval() {
  if [ "$MONGO_MODE" = docker ]; then docker exec mongo mongosh agile_data_science --quiet --eval "$1"
  else mongosh agile_data_science --quiet --eval "$1"; fi
}
N=""
for _ in $(seq 1 20); do   # Mongo puede abrir el puerto antes de aceptar consultas
  N=$(mongo_eval 'db.origin_dest_distances.countDocuments()' 2>/dev/null | tail -1)
  [[ "$N" =~ ^[0-9]+$ ]] && break; sleep 1
done
if [ "${N:-0}" -gt 4000 ] 2>/dev/null; then
  echo "   ya importadas ($N documentos)"
elif [ "$MONGO_MODE" = docker ]; then
  docker cp data/origin_dest_distances.jsonl mongo:/tmp/ && \
  docker exec mongo mongoimport -d agile_data_science -c origin_dest_distances --file /tmp/origin_dest_distances.jsonl && \
  mongo_eval 'db.origin_dest_distances.createIndex({Origin: 1, Dest: 1})'
else
  ./resources/import_distances.sh
fi

echo "== 3/5 Kafka (9092) y topic flight-delay-ml-request"
if puerto_abierto 9092; then
  echo "   ya estaba arrancado"
else
  LOGDIR_KAFKA=$(grep '^log.dirs=' "$KAFKA_HOME/config/server.properties" | cut -d= -f2)
  if [ ! -f "$LOGDIR_KAFKA/meta.properties" ]; then
    echo "   formateando almacenamiento KRaft (primera vez o /tmp borrado)"
    KAFKA_CLUSTER_ID="$("$KAFKA_HOME/bin/kafka-storage.sh" random-uuid)"
    "$KAFKA_HOME/bin/kafka-storage.sh" format --standalone -t "$KAFKA_CLUSTER_ID" -c "$KAFKA_HOME/config/server.properties" >/dev/null
  fi
  nohup "$KAFKA_HOME/bin/kafka-server-start.sh" "$KAFKA_HOME/config/server.properties" > "$BDFI_LOGS/kafka.log" 2>&1 < /dev/null &
  esperar_puerto 9092 60 || { echo "ERROR: Kafka no arranca, mira $BDFI_LOGS/kafka.log"; exit 1; }
  sleep 3
fi
"$KAFKA_HOME/bin/kafka-topics.sh" --create --if-not-exists --bootstrap-server localhost:9092 \
  --replication-factor 1 --partitions 1 --topic flight-delay-ml-request 2>/dev/null
"$KAFKA_HOME/bin/kafka-topics.sh" --bootstrap-server localhost:9092 --list 2>/dev/null | grep -q flight-delay-ml-request \
  && echo "   OK topic flight-delay-ml-request" || { echo "ERROR: no existe el topic"; exit 1; }

echo "== 4/5 Job de predicción Spark Streaming (MakePrediction)"
[ -f "$PREDICTOR_JAR" ] || { echo "ERROR: falta el JAR, ejecuta antes despliegue/01_preparar.sh"; exit 1; }
if pgrep -f es.upm.dit.ging.predictor.MakePrediction >/dev/null; then
  echo "   ya estaba arrancado"
else
  # El job guarda el checkpoint en /tmp: lo limpiamos para que no arrastre offsets de un Kafka anterior.
  rm -rf /tmp/offsets /tmp/commits /tmp/metadata /tmp/.metadata.crc /tmp/sources /tmp/state
  nohup spark-submit --class es.upm.dit.ging.predictor.MakePrediction --packages "$SPARK_PACKAGES" \
    --driver-java-options "-Dlog4j2.configurationFile=file:$PROJECT_HOME/despliegue/log4j2.properties" \
    "$PREDICTOR_JAR" > "$BDFI_LOGS/predictor.log" 2>&1 < /dev/null &
  echo -n "   esperando a que el streaming esté listo "
  for _ in $(seq 1 180); do
    grep -q "Batch: 0" "$BDFI_LOGS/predictor.log" 2>/dev/null && break
    if ! pgrep -f es.upm.dit.ging.predictor.MakePrediction >/dev/null; then
      echo; echo "ERROR: el job ha muerto. Últimas líneas de $BDFI_LOGS/predictor.log:"; tail -30 "$BDFI_LOGS/predictor.log"; exit 1
    fi
    echo -n "."; sleep 1
  done
  echo; grep -q "Batch: 0" "$BDFI_LOGS/predictor.log" && echo "   OK" || echo "   AVISO: aún no veo 'Batch: 0', revisa $BDFI_LOGS/predictor.log"
fi

echo "== 5/5 Web Flask (5001)"
if puerto_abierto 5001; then
  echo "   ya estaba arrancada"
else
  cd resources/web
  nohup python3 predict_flask.py > "$BDFI_LOGS/flask.log" 2>&1 < /dev/null &
  cd "$PROJECT_HOME"
  esperar_puerto 5001 60 && echo "   OK" || { echo "ERROR: Flask no arranca, mira $BDFI_LOGS/flask.log"; exit 1; }
fi

echo
echo "================================================================"
echo " TODO ARRANCADO. Abre en el navegador:"
echo "   http://localhost:5001/flights/delays/predict_kafka"
echo " Ver las predicciones del job Spark en directo:  tail -f logs/predictor.log"
echo " Prueba automática:                             bash despliegue/probar_prediccion.sh"
echo "================================================================"
