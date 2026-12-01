# Despliegue básico: guía rápida (evaluación del 2 de diciembre)

Objetivo: tener funcionando la arquitectura del `README.md` **sin modificar el código y sin Docker**
(solo se cambia `base_path` en `MakePrediction.scala`, como indica el README) y lanzar una predicción
desde la web delante del profesor a las 17:35.

```
Navegador ──► Flask (5001) ──► Kafka topic flight-delay-ml-request ──► Spark Streaming (MakePrediction.scala)
    ▲                                                                        │ carga el RandomForest de models/
    └──── polling cada 1 s ◄── Flask lee de Mongo ◄── flight_delay_ml_response ◄┘
```

Versiones (las que exige el enunciado): Java 17, Spark 4.1.1, Scala 2.13, Kafka 2.13-4.2.0 (KRaft),
MongoDB 7.0.x, Python 3.10 a 3.12.

> **Python 3.13 NO sirve**: `pyelasticsearch` (lo importa `predict_flask.py`) revienta al importar.
> Usa 3.10, 3.11 o 3.12 (Ubuntu 22.04 trae 3.10 y Ubuntu 24.04 trae 3.12).

---

## ¿Dónde lo despliego?

| Opción | Cuándo | Notas |
|---|---|---|
| **Tu portátil con WSL2 (Ubuntu 22.04)** | Recomendado: lo dejas todo listo la víspera | En PowerShell como admin: `wsl --install -d Ubuntu-22.04`. Clona el repo **dentro de Linux** (`~/`), no en `/mnt/c/...` |
| PC del laboratorio (Ubuntu) | Plan B | Mongo ya está instalado. Si tu `$HOME` no se conserva entre sesiones, tendrás que repetir la instalación (unos 10-15 min con buena red) |

Desde Windows, el navegador abre `http://localhost:5001/...` aunque Flask corra dentro de WSL2.

---

## A. La víspera (con internet, una sola vez)

```bash
git clone https://github.com/javifo34/practica_creativa.git   # si el PR aún no está fusionado: añade -b claude/project-thread-9me779
cd practica_creativa

bash despliegue/00_instalar.sh            # Java 17, Spark 4.1.1, Kafka 4.2.0, sbt y venv en ~/bdfi-tools (sin sudo)
bash despliegue/00b_instalar_mongo_ubuntu.sh   # SOLO si no tienes Mongo (tu Ubuntu/WSL; pide sudo)
bash despliegue/01_preparar.sh            # datos + ENTRENA el modelo + base_path + JAR + precarga de paquetes
bash despliegue/arrancar.sh               # arranca todo
bash despliegue/probar_prediccion.sh      # debe imprimir "Predicción N: ..."
```

Después abre `http://localhost:5001/flights/delays/predict_kafka`, pulsa **Submit** y comprueba que
aparece el resultado (p. ej. *Slightly Late (0-30 Minute Delay)*). Si todo va bien:
`bash despliegue/parar.sh` y a dormir.

Tiempos medidos en una máquina de 4 núcleos: instalación ≈ lo que tarde la descarga (Spark pesa 570 MB),
entrenamiento ≈ 3 min (accuracy 0,59), `arrancar.sh` ≈ 30 s, cada predicción ≈ 2-3 s.

**Plan C si el entrenamiento falla en tu máquina:** el repo trae los 7 modelos ya entrenados con Spark 4.1.1
(`despliegue/modelos_preentrenados.zip`, mismos ficheros que genera `train_spark_mllib_model.py`):

```bash
unzip -o despliegue/modelos_preentrenados.zip      # crea models/
SALTAR_ENTRENAMIENTO=1 bash despliegue/01_preparar.sh
```

Aun así, conviene entrenar tú (el profesor puede preguntar por el entrenamiento).

Si en `00_instalar.sh` algo ya lo tienes (p. ej. Java 17 o Spark con sdkman), lo detecta y lo salta;
también puedes exportar `JAVA_HOME`, `SPARK_HOME` o `KAFKA_HOME` antes de lanzar los scripts.

## B. El día 2 en clase (antes de las 17:35)

- [ ] Abrir terminal Ubuntu/WSL → `cd ~/practica_creativa`
- [ ] `bash despliegue/arrancar.sh` (≈1 min; cada paso dice OK)
- [ ] `bash despliegue/probar_prediccion.sh` → sale una predicción
- [ ] Abrir `http://localhost:5001/flights/delays/predict_kafka` en el navegador (con la consola JS abierta, F12, para ver el polling)
- [ ] En otra terminal: `tail -f logs/predictor.log` (se ve cada predicción en la consola de Spark)
- [ ] Opcional, para enseñar Mongo: `mongosh agile_data_science --eval 'db.flight_delay_ml_response.find().sort({_id:-1}).limit(1)'`

Cuando venga el profesor: rellenar el formulario (valores por defecto: DepDelay 5, AA, 2016-12-25, ATL → SFO) y **Submit**.
Otros ejemplos válidos: `DL`, `JFK → LAX`, `ORD → ATL`. El origen/destino debe existir en la tabla de distancias.

**No hace falta volver a entrenar.** Los modelos están en `models/` desde la víspera.

---

## Qué hace cada script

| Script | Qué hace |
|---|---|
| `env.sh` | Variables (`PROJECT_HOME`, `JAVA_HOME`, `SPARK_HOME`, `KAFKA_HOME`, venv). Lo cargan los demás |
| `00_instalar.sh` | Descarga e instala las herramientas en `~/bdfi-tools` sin sudo |
| `00b_instalar_mongo_ubuntu.sh` | Instala MongoDB 7.0 desde el repo oficial (sudo) |
| `01_preparar.sh` | `download_data.sh` (sin modelos sklearn), `train_spark_mllib_model.py`, pone tu ruta en `base_path`, `sbt package`, precarga los `--packages` |
| `arrancar.sh` | `mongod --dbpath ./data_mongo` (o el que ya haya), `import_distances.sh`, Kafka KRaft + topic, `spark-submit` del job, `predict_flask.py` |
| `probar_prediccion.sh` | Hace el mismo POST que el formulario y el mismo polling que el navegador |
| `parar.sh` | Para todo |

Logs de cada servicio en `logs/` (`kafka.log`, `mongod.log`, `predictor.log`, `flask.log`, `entrenamiento.log`).

### Comandos equivalentes a mano (por si te preguntan o falla un script)

```bash
source despliegue/env.sh
# Mongo
mongod --port 27017 --dbpath ./data_mongo --oplogSize 50
./resources/import_distances.sh
# Kafka (KRaft)
cd $KAFKA_HOME
KAFKA_CLUSTER_ID="$(bin/kafka-storage.sh random-uuid)"
bin/kafka-storage.sh format --standalone -t $KAFKA_CLUSTER_ID -c config/server.properties
bin/kafka-server-start.sh config/server.properties
bin/kafka-topics.sh --create --bootstrap-server localhost:9092 --replication-factor 1 --partitions 1 --topic flight-delay-ml-request
# Job de predicción
spark-submit --class es.upm.dit.ging.predictor.MakePrediction --packages $SPARK_PACKAGES $PREDICTOR_JAR
# Web
cd $PROJECT_HOME/resources/web && python3 predict_flask.py
```

---

## Problemas típicos

| Síntoma | Causa y solución |
|---|---|
| `AttributeError: 'NoneType' object has no attribute 'end'` al arrancar Flask | Estás con Python 3.13. Borra `~/bdfi-tools/venv`, instala python3.12 y repite `00_instalar.sh` |
| Flask tarda y da `NoBrokersAvailable` | Kafka no está arrancado. `arrancar.sh` lo arranca antes que Flask |
| La web se queda en *Processing...* | El job de Spark no está corriendo o falló: `tail -50 logs/predictor.log` |
| `Partition ... offset was changed ... data loss` en el job | Checkpoint viejo en `/tmp` tras reformatear Kafka. `arrancar.sh` lo limpia; a mano: `rm -rf /tmp/offsets /tmp/commits /tmp/metadata /tmp/sources` |
| `Path does not exist: .../models/...` | `base_path` no apunta a tu carpeta o no has entrenado. Repite `01_preparar.sh` |
| `TypeError: 'NoneType' object is not subscriptable` en Flask | El par origen-destino no está en Mongo o no se importaron las distancias |
| Kafka no arranca tras reiniciar | `/tmp/kraft-combined-logs` se borró: `arrancar.sh` lo vuelve a formatear solo |
| `spark-submit` da `:::: ERRORS` / `module not found` al bajar paquetes | Sin internet o proxy de la red. Prueba otra red; los paquetes quedan en `~/.ivy2.5.2` tras la primera vez (por eso `01_preparar.sh` los precarga) |
| `git pull` se queja de `MakePrediction.scala` modificado | Es el `base_path` que pone `01_preparar.sh`. `git stash`, `git pull` y vuelve a ejecutar `01_preparar.sh` |
| Puerto ocupado (27017, 9092, 5001) | Ya hay algo arrancado. `bash despliegue/parar.sh` y otra vez `arrancar.sh` |

---

## Chuleta para las preguntas del profesor

- **Entrenamiento** (`resources/train_spark_mllib_model.py`, batch con PySpark): lee
  `simple_flight_delay_features.jsonl.bz2` (vuelos de 2015), crea `Route = Origin-Dest`, discretiza
  `ArrDelay` con un `Bucketizer` en 4 clases (cortes −15, 0, 30 min), indexa `Carrier/Origin/Dest/Route`
  con `StringIndexer`, junta todo en un vector con `VectorAssembler` (DepDelay, Distance, DayOfMonth,
  DayOfWeek, DayOfYear + índices) y entrena un `RandomForestClassifier`. Guarda bucketizer, indexers,
  assembler y modelo en `models/`.
- **Clases de la predicción**: 0 = llega 15+ min antes, 1 = 0-15 min antes, 2 = 0-30 min tarde, 3 = 30+ min tarde.
- **Flask** (`predict_flask.py`): `POST /flights/delays/predict/classify_realtime` completa los campos
  derivados (Distance desde Mongo `origin_dest_distances`, DayOfYear/Month/Week desde la fecha,
  Timestamp, UUID), publica el JSON en el topic Kafka `flight-delay-ml-request` y devuelve el UUID.
  El navegador consulta cada segundo `/flights/delays/predict/classify_realtime/response/<UUID>`.
- **Job Spark** (`MakePrediction.scala`, Structured Streaming): `readStream` de Kafka → `from_json` con
  el esquema → añade `Route` → `VectorAssembler` → `RandomForestClassificationModel.transform` →
  `writeStream` a Mongo (`agile_data_science.flight_delay_ml_response`) y a consola. Checkpoint en `/tmp`.
- **Kafka en modo KRaft**: sin ZooKeeper, el propio broker hace de controller (`--standalone`).
- **Por qué `--packages`**: el JAR no incluye el conector de Kafka para Spark ni el de MongoDB;
  spark-submit los descarga de Maven (`spark-sql-kafka-0-10_2.13:4.1.1`, `mongo-spark-connector_2.13:10.4.1`).
- **Modo de ejecución**: `master("local[*]")`, todo en un único proceso con tantos hilos como núcleos
  (en la evaluación final tendrá que ir a un clúster Spark).
