#!/usr/bin/env bash
# Para Flask, el job de Spark, Kafka y el mongod lanzado por arrancar.sh.
source "$(dirname "$0")/env.sh"
cd "$PROJECT_HOME"
pkill -f predict_flask.py && echo "Flask parado"
pkill -f es.upm.dit.ging.predictor.MakePrediction && echo "Job Spark parado"
"$KAFKA_HOME/bin/kafka-server-stop.sh" >/dev/null 2>&1 && echo "Kafka parado"
if pgrep -f "mongod --port 27017 --dbpath ./data_mongo" >/dev/null; then
  mongod --dbpath ./data_mongo --shutdown >/dev/null 2>&1 || pkill -f "mongod --port 27017 --dbpath ./data_mongo"
  echo "mongod parado"
fi
docker stop mongo >/dev/null 2>&1 && echo "Contenedor mongo parado"
true
