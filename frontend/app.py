import os
import time
from datetime import datetime

from flask import Flask, Response, jsonify, render_template, request
from prometheus_client import Counter, Gauge, Histogram, generate_latest

app = Flask(__name__)

# ── Métricas del juego ──────────────────────────────────────────────────────
GAMES_STARTED = Counter(
    "tetris_games_started_total",
    "Total de partidas de Tetris iniciadas",
)
GAMES_OVER = Counter(
    "tetris_games_over_total",
    "Total de partidas de Tetris terminadas (game over)",
)
SCORE_TOTAL = Counter(
    "tetris_score_total",
    "Puntuación acumulada de todas las partidas",
)
LINES_CLEARED = Counter(
    "tetris_lines_cleared_total",
    "Total de líneas eliminadas en todas las partidas",
)
PIECES_PLACED = Counter(
    "tetris_pieces_placed_total",
    "Total de piezas colocadas en todas las partidas",
)
LEVEL_REACHED = Gauge(
    "tetris_level_reached",
    "Nivel más alto alcanzado en la sesión actual",
)

# ── Métricas web ─────────────────────────────────────────────────────────────
PAGE_VISITS = Counter(
    "tetris_page_visits_total",
    "Total de visitas a la página del juego",
    ["path", "method", "status"],
)
REQUEST_LATENCY = Histogram(
    "tetris_request_latency_seconds",
    "Tiempo de respuesta de la aplicación",
    ["path"],
)

_max_level = 0


@app.before_request
def before_request():
    request.start_time = time.time()


@app.after_request
def after_request(response):
    path = request.path
    elapsed = time.time() - request.start_time
    REQUEST_LATENCY.labels(path=path).observe(elapsed)
    if path != "/metrics":
        PAGE_VISITS.labels(
            path=path,
            method=request.method,
            status=response.status_code,
        ).inc()
    return response


@app.route("/")
def home():
    return render_template("index.html", year=datetime.now().year)


@app.route("/api/score", methods=["POST"])
def score():
    global _max_level
    data = request.get_json(silent=True) or {}
    event = data.get("event", "")

    if event == "game_start":
        GAMES_STARTED.inc()

    elif event == "game_over":
        GAMES_OVER.inc()
        score_val = max(0, int(data.get("score", 0)))
        lines_val = max(0, int(data.get("lines", 0)))
        pieces_val = max(0, int(data.get("pieces", 0)))
        level_val = max(1, int(data.get("level", 1)))
        if score_val > 0:
            SCORE_TOTAL.inc(score_val)
        if lines_val > 0:
            LINES_CLEARED.inc(lines_val)
        if pieces_val > 0:
            PIECES_PLACED.inc(pieces_val)
        if level_val > _max_level:
            _max_level = level_val
            LEVEL_REACHED.set(level_val)

    elif event == "lines_cleared":
        lines_val = max(0, int(data.get("lines", 0)))
        if lines_val > 0:
            LINES_CLEARED.inc(lines_val)

    elif event == "piece_placed":
        PIECES_PLACED.inc()

    return jsonify({"ok": True})


@app.route("/metrics")
def metrics():
    return Response(generate_latest(), mimetype="text/plain; version=0.0.4")


if __name__ == "__main__":
    port = int(os.getenv("PORT", "5000"))
    app.run(host="0.0.0.0", port=port)
