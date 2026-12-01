#!/usr/bin/env bash
# Variables de entorno de la práctica. Uso:  source despliegue/env.sh
# Si ya tienes Java 17 / Spark 4.1.1 / Kafka 4.2.0 instalados en otro sitio (p.ej. con sdkman),
# exporta JAVA_HOME, SPARK_HOME o KAFKA_HOME antes de hacer el source y se respetan.

export PROJECT_HOME="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export BDFI_TOOLS="${BDFI_TOOLS:-$HOME/bdfi-tools}"

[ -d "$BDFI_TOOLS/jdk-17" ]                   && export JAVA_HOME="$BDFI_TOOLS/jdk-17"
[ -d "$BDFI_TOOLS/spark-4.1.1-bin-hadoop3" ]  && export SPARK_HOME="$BDFI_TOOLS/spark-4.1.1-bin-hadoop3"
[ -d "$BDFI_TOOLS/kafka_2.13-4.2.0" ]         && export KAFKA_HOME="$BDFI_TOOLS/kafka_2.13-4.2.0"
[ -d "$BDFI_TOOLS/sbt" ]                      && export PATH="$BDFI_TOOLS/sbt/bin:$PATH"
[ -n "$JAVA_HOME" ]  && export PATH="$JAVA_HOME/bin:$PATH"
[ -n "$SPARK_HOME" ] && export PATH="$SPARK_HOME/bin:$PATH"
[ -n "$KAFKA_HOME" ] && export PATH="$KAFKA_HOME/bin:$PATH"

# Entorno virtual de Python (fuera del repo para no mezclarlo con la carpeta env/ que trae el repo)
export BDFI_VENV="${BDFI_VENV:-$BDFI_TOOLS/venv}"
if [ -f "$BDFI_VENV/bin/activate" ]; then
  # shellcheck disable=SC1091
  source "$BDFI_VENV/bin/activate"
  export PYSPARK_PYTHON="$BDFI_VENV/bin/python"
fi

# Más memoria para el driver de Spark al entrenar (no cambia el código)
export PYSPARK_SUBMIT_ARGS="${PYSPARK_SUBMIT_ARGS:---driver-memory 4g pyspark-shell}"

# Paquetes que pide el README para spark-submit
export SPARK_PACKAGES="org.mongodb.spark:mongo-spark-connector_2.13:10.4.1,org.apache.spark:spark-sql-kafka-0-10_2.13:4.1.1"
export PREDICTOR_JAR="$PROJECT_HOME/flight_prediction/target/scala-2.13/flight_prediction_2.13-0.1.jar"
export BDFI_LOGS="$PROJECT_HOME/logs"
mkdir -p "$BDFI_LOGS"
