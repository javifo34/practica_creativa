#!/usr/bin/env bash
# Lanza una predicción igual que el formulario web y espera la respuesta (polling), como hace el navegador.
# Uso: bash despliegue/probar_prediccion.sh [DepDelay] [Carrier] [FlightDate] [Origin] [Dest]
DEP=${1:-5}; CARRIER=${2:-AA}; DATE=${3:-2016-12-25}; ORIG=${4:-ATL}; DEST=${5:-SFO}
BASE=http://localhost:5001
R=$(curl -s -X POST "$BASE/flights/delays/predict/classify_realtime" \
  --data-urlencode "DepDelay=$DEP" --data-urlencode "Carrier=$CARRIER" --data-urlencode "FlightDate=$DATE" \
  --data-urlencode "Origin=$ORIG" --data-urlencode "Dest=$DEST" --data-urlencode "FlightNum=1519")
echo "Petición enviada: $R"
ID=$(echo "$R" | python3 -c 'import sys,json; print(json.load(sys.stdin)["id"])') || { echo "ERROR: Flask no respondió bien"; exit 1; }
for i in $(seq 1 60); do
  P=$(curl -s "$BASE/flights/delays/predict/classify_realtime/response/$ID")
  if echo "$P" | grep -q '"OK"'; then
    echo "Respuesta tras ${i}s:"; echo "$P" | python3 -m json.tool
    PRED=$(echo "$P" | python3 -c 'import sys,json; print(json.load(sys.stdin)["prediction"]["Prediction"])')
    case "${PRED%%.*}" in
      0) echo ">> Predicción 0: Early (15+ minutos antes)";;
      1) echo ">> Predicción 1: Slightly Early (0-15 minutos antes)";;
      2) echo ">> Predicción 2: Slightly Late (0-30 minutos de retraso)";;
      3) echo ">> Predicción 3: Very Late (30+ minutos de retraso)";;
    esac
    exit 0
  fi
  sleep 1
done
echo "ERROR: sin respuesta en 60 s. Revisa logs/predictor.log"; exit 1
