#!/usr/bin/env bash
# Preparación (la VÍSPERA, con internet): descarga datos, entrena el modelo, ajusta base_path,
# compila el JAR y precarga los paquetes de spark-submit. Se puede repetir sin problema.
set -euo pipefail
source "$(dirname "$0")/env.sh"
cd "$PROJECT_HOME"

echo "== 1/5 Datos de entrenamiento y distancias"
mkdir -p data
[ -s data/simple_flight_delay_features.jsonl.bz2 ] || curl -fL -o data/simple_flight_delay_features.jsonl.bz2 http://s3.amazonaws.com/agile_data_science/simple_flight_delay_features.jsonl.bz2
[ -s data/origin_dest_distances.jsonl ]           || curl -fL -o data/origin_dest_distances.jsonl http://s3.amazonaws.com/agile_data_science/origin_dest_distances.jsonl
ls -lh data/

echo "== 2/5 Entrenamiento del modelo (PySpark MLlib, 3-6 min)"
if [ "${SALTAR_ENTRENAMIENTO:-0}" = "1" ] && [ -d models/spark_random_forest_classifier.flight_delays.5.0.bin ]; then
  echo "   (saltado: ya hay modelo en models/)"
else
  python3 resources/train_spark_mllib_model.py . 2>&1 | tee "$BDFI_LOGS/entrenamiento.log" | grep -E "Accuracy|Error|error" || true
fi
for m in arrival_bucketizer_2.0.bin numeric_vector_assembler.bin spark_random_forest_classifier.flight_delays.5.0.bin \
         string_indexer_model_Carrier.bin string_indexer_model_Origin.bin string_indexer_model_Dest.bin string_indexer_model_Route.bin; do
  [ -d "models/$m" ] || { echo "ERROR: falta models/$m (mira $BDFI_LOGS/entrenamiento.log)"; exit 1; }
done
echo "   OK: 7 modelos en $PROJECT_HOME/models"

echo "== 3/5 base_path en MakePrediction.scala -> $PROJECT_HOME"
SCALA=flight_prediction/src/main/scala/es/upm/dit/ging/predictor/MakePrediction.scala
sed -i "s#val base_path= \".*\"#val base_path= \"$PROJECT_HOME\"#" "$SCALA"
grep -n 'val base_path' "$SCALA"

echo "== 4/5 Compilando el JAR con sbt"
(cd flight_prediction && sbt -batch package)
ls -lh "$PREDICTOR_JAR"

echo "== 5/5 Precargando paquetes de spark-submit (Kafka y Mongo connector)"
spark-submit --packages "$SPARK_PACKAGES" --class org.apache.spark.examples.SparkPi \
  "$SPARK_HOME"/examples/jars/spark-examples_2.13-4.1.1.jar 2 2>&1 | grep -E "Pi is roughly|ERROR" || true

echo
echo "Preparación terminada. Para arrancar todo:  bash despliegue/arrancar.sh"
