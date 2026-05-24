#!/bin/bash
set -e

# --- Log de arranque ---
exec > /var/log/user-data.log 2>&1
echo "=== Inicio user_data $(date) ==="

# --- Actualizar el sistema ---
dnf update -y

# --- Instalar Docker y Git ---
dnf install -y docker git
systemctl enable docker
systemctl start docker

# --- Instalar Docker Compose v2 (plugin oficial) ---
mkdir -p /usr/local/lib/docker/cli-plugins
curl -SL "https://github.com/docker/compose/releases/download/v2.27.1/docker-compose-linux-x86_64" \
  -o /usr/local/lib/docker/cli-plugins/docker-compose
chmod +x /usr/local/lib/docker/cli-plugins/docker-compose

# --- Agregar ec2-user al grupo docker ---
usermod -aG docker ec2-user

# --- Directorio del proyecto ---
PROJECT_DIR="/home/ec2-user/ProyectoFinalTelematica"
mkdir -p "$PROJECT_DIR/frontend/templates"
mkdir -p "$PROJECT_DIR/backend/prometheus"
mkdir -p "$PROJECT_DIR/backend/grafana/dashboards"
mkdir -p "$PROJECT_DIR/backend/grafana/provisioning/dashboards"
mkdir -p "$PROJECT_DIR/backend/grafana/provisioning/datasources"

# ── frontend/requirements.txt ─────────────────────────────────────────────────
cat > "$PROJECT_DIR/frontend/requirements.txt" << 'EOF'
flask==3.0.3
gunicorn==22.0.0
prometheus-client==0.20.0
EOF

# ── frontend/Dockerfile ───────────────────────────────────────────────────────
cat > "$PROJECT_DIR/frontend/Dockerfile" << 'EOF'
FROM python:3.11.9-slim-bookworm
ENV PYTHONDONTWRITEBYTECODE=1
ENV PYTHONUNBUFFERED=1
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY app.py .
COPY templates ./templates
EXPOSE 5000
CMD ["gunicorn", "--bind", "0.0.0.0:5000", "--workers", "1", "--threads", "4", "app:app"]
EOF

# ── frontend/app.py ───────────────────────────────────────────────────────────
cat > "$PROJECT_DIR/frontend/app.py" << 'EOF'
import os
import time
from datetime import datetime
from flask import Flask, Response, jsonify, render_template, request
from prometheus_client import Counter, Gauge, Histogram, generate_latest

app = Flask(__name__)

GAMES_STARTED   = Counter("tetris_games_started_total", "Partidas iniciadas")
GAMES_OVER      = Counter("tetris_games_over_total",    "Partidas terminadas")
SCORE_TOTAL     = Counter("tetris_score_total",          "Puntuacion acumulada")
LINES_CLEARED   = Counter("tetris_lines_cleared_total",  "Lineas eliminadas")
PIECES_PLACED   = Counter("tetris_pieces_placed_total",  "Piezas colocadas")
LEVEL_REACHED   = Gauge(  "tetris_level_reached",        "Nivel mas alto")
PAGE_VISITS     = Counter("tetris_page_visits_total",    "Visitas", ["path","method","status"])
REQUEST_LATENCY = Histogram("tetris_request_latency_seconds", "Latencia", ["path"])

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
        PAGE_VISITS.labels(path=path, method=request.method, status=response.status_code).inc()
    return response

@app.route("/")
def home():
    return render_template("index.html", year=datetime.now().year)

@app.route("/api/score", methods=["POST"])
def score():
    global _max_level
    data  = request.get_json(silent=True) or {}
    event = data.get("event", "")
    if event == "game_start":
        GAMES_STARTED.inc()
    elif event == "game_over":
        GAMES_OVER.inc()
        sv = max(0, int(data.get("score",  0)))
        lv = max(0, int(data.get("lines",  0)))
        pv = max(0, int(data.get("pieces", 0)))
        ev = max(1, int(data.get("level",  1)))
        if sv > 0: SCORE_TOTAL.inc(sv)
        if lv > 0: LINES_CLEARED.inc(lv)
        if pv > 0: PIECES_PLACED.inc(pv)
        if ev > _max_level:
            _max_level = ev
            LEVEL_REACHED.set(ev)
    elif event == "lines_cleared":
        lv = max(0, int(data.get("lines", 0)))
        if lv > 0: LINES_CLEARED.inc(lv)
    elif event == "piece_placed":
        PIECES_PLACED.inc()
    return jsonify({"ok": True})

@app.route("/metrics")
def metrics():
    return Response(generate_latest(), mimetype="text/plain; version=0.0.4")

if __name__ == "__main__":
    port = int(os.getenv("PORT", "5000"))
    app.run(host="0.0.0.0", port=port)
EOF

# ── frontend/templates/index.html ────────────────────────────────────────────
cat > "$PROJECT_DIR/frontend/templates/index.html" << 'HTMLEOF'
<!DOCTYPE html>
<html lang="es">
<head>
  <meta charset="UTF-8"/>
  <meta name="viewport" content="width=device-width, initial-scale=1.0"/>
  <title>Tetris Telematica</title>
  <style>
    *{margin:0;padding:0;box-sizing:border-box;}
    body{background:#0d0d1a;color:#fff;font-family:'Segoe UI',sans-serif;display:flex;flex-direction:column;align-items:center;justify-content:center;min-height:100vh;}
    h1{font-size:2.5rem;color:#00d4ff;margin-bottom:1rem;text-shadow:0 0 20px #00d4ff;}
    #game-container{display:flex;gap:2rem;align-items:flex-start;}
    canvas{border:2px solid #00d4ff;box-shadow:0 0 20px rgba(0,212,255,0.3);}
    #side-panel{width:160px;}
    .panel-box{background:rgba(255,255,255,0.05);border:1px solid rgba(0,212,255,0.2);border-radius:8px;padding:12px;margin-bottom:12px;}
    .panel-box h3{color:#00d4ff;font-size:0.8rem;text-transform:uppercase;letter-spacing:1px;margin-bottom:8px;}
    .panel-box p{font-size:1.2rem;font-weight:bold;color:#fff;}
    #next-canvas{display:block;margin:0 auto;}
    #controls{margin-top:1rem;font-size:0.75rem;color:#888;text-align:center;}
    #controls span{display:block;margin:2px 0;}
    #msg{position:fixed;top:50%;left:50%;transform:translate(-50%,-50%);background:rgba(0,0,0,0.9);border:2px solid #00d4ff;border-radius:12px;padding:2rem;text-align:center;display:none;z-index:100;}
    #msg h2{color:#00d4ff;font-size:2rem;margin-bottom:1rem;}
    #msg button{background:#00d4ff;color:#000;border:none;padding:0.7rem 2rem;border-radius:6px;font-size:1rem;font-weight:bold;cursor:pointer;margin-top:0.5rem;}
  </style>
</head>
<body>
<h1>TETRIS</h1>
<div id="game-container">
  <canvas id="board" width="300" height="600"></canvas>
  <div id="side-panel">
    <div class="panel-box"><h3>Siguiente</h3><canvas id="next-canvas" width="120" height="120"></canvas></div>
    <div class="panel-box"><h3>Puntos</h3><p id="score">0</p></div>
    <div class="panel-box"><h3>Nivel</h3><p id="level">1</p></div>
    <div class="panel-box"><h3>Lineas</h3><p id="lines">0</p></div>
    <div id="controls">
      <span>Flechas: Mover/Rotar</span>
      <span>Espacio: Caida rapida</span>
      <span>P: Pausa</span>
    </div>
  </div>
</div>
<div id="msg">
  <h2 id="msg-title">GAME OVER</h2>
  <p id="msg-score"></p>
  <button onclick="startGame()">Jugar de nuevo</button>
</div>
<script>
const COLS=10,ROWS=20,SZ=30;
const COLORS=['','#FF0D72','#0DC2FF','#0DFF72','#F538FF','#FF8E0D','#FFE138','#3877FF'];
const SHAPES=[
  [],
  [[1,1,1,1]],
  [[2,2],[2,2]],
  [[0,3,0],[3,3,3]],
  [[0,4,4],[4,4,0]],
  [[5,5,0],[0,5,5]],
  [[6,0],[6,0],[6,6]],
  [[0,7],[0,7],[7,7]]
];
const canvas=document.getElementById('board');
const ctx=canvas.getContext('2d');
const nCanvas=document.getElementById('next-canvas');
const nCtx=nCanvas.getContext('2d');
let board,piece,nextPiece,score,level,lines,gameOver,paused,raf,dropCounter,lastTime;
let totalPieces=0,sessionScore=0,sessionLines=0;

function newBoard(){return Array.from({length:ROWS},()=>Array(COLS).fill(0));}
function randPiece(){
  const t=Math.floor(Math.random()*7)+1;
  return{type:t,shape:SHAPES[t].map(r=>[...r]),x:Math.floor((COLS-SHAPES[t][0].length)/2),y:0};
}
function drawBlock(c,x,y,color,size){
  size=size||SZ;
  c.fillStyle=color;c.fillRect(x*size+1,y*size+1,size-2,size-2);
  c.fillStyle='rgba(255,255,255,0.2)';c.fillRect(x*size+1,y*size+1,size-2,4);
}
function drawBoard(){
  ctx.fillStyle='#0d0d1a';ctx.fillRect(0,0,canvas.width,canvas.height);
  ctx.strokeStyle='rgba(255,255,255,0.05)';
  for(var r=0;r<ROWS;r++)for(var c=0;c<COLS;c++){
    if(board[r][c])drawBlock(ctx,c,r,COLORS[board[r][c]]);
    else ctx.strokeRect(c*SZ,r*SZ,SZ,SZ);
  }
}
function drawPiece(){
  piece.shape.forEach(function(row,r){row.forEach(function(v,c){
    if(v)drawBlock(ctx,piece.x+c,piece.y+r,COLORS[piece.type]);
  });});
}
function drawGhost(){
  var gy=piece.y;
  while(!collides(piece.x,gy+1,piece.shape))gy++;
  ctx.globalAlpha=0.2;
  piece.shape.forEach(function(row,r){row.forEach(function(v,c){
    if(v)drawBlock(ctx,piece.x+c,gy+r,COLORS[piece.type]);
  });});
  ctx.globalAlpha=1;
}
function drawNext(){
  nCtx.fillStyle='#0d0d1a';nCtx.fillRect(0,0,120,120);
  var s=20,sh=nextPiece.shape;
  var ox=Math.floor((6-sh[0].length)/2),oy=Math.floor((6-sh.length)/2);
  sh.forEach(function(row,r){row.forEach(function(v,c){
    if(v)drawBlock(nCtx,ox+c,oy+r,COLORS[nextPiece.type],s);
  });});
}
function collides(x,y,shape){
  return shape.some(function(row,r){return row.some(function(v,c){
    if(!v)return false;
    var nx=x+c,ny=y+r;
    return nx<0||nx>=COLS||ny>=ROWS||(ny>=0&&board[ny][nx]);
  });});
}
function rotate(shape){return shape[0].map(function(_,i){return shape.map(function(r){return r[i];}).reverse();});}
function postScore(data){fetch('/api/score',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(data)});}
function lock(){
  piece.shape.forEach(function(row,r){row.forEach(function(v,c){
    if(v&&piece.y+r>=0)board[piece.y+r][piece.x+c]=piece.type;
  });});
  totalPieces++;
  postScore({event:'piece_placed'});
  var cleared=0;
  for(var r=ROWS-1;r>=0;r--){
    if(board[r].every(function(v){return v;})){
      board.splice(r,1);board.unshift(Array(COLS).fill(0));cleared++;r++;
    }
  }
  if(cleared){
    var pts=[0,100,300,500,800][cleared]*level;
    score+=pts;sessionScore+=pts;lines+=cleared;sessionLines+=cleared;
    level=Math.floor(lines/10)+1;
    document.getElementById('score').textContent=score;
    document.getElementById('lines').textContent=lines;
    document.getElementById('level').textContent=level;
    postScore({event:'lines_cleared',lines:cleared});
  }
  piece=nextPiece;nextPiece=randPiece();drawNext();
  if(collides(piece.x,piece.y,piece.shape)){
    gameOver=true;cancelAnimationFrame(raf);
    postScore({event:'game_over',score:sessionScore,lines:sessionLines,pieces:totalPieces,level:level});
    document.getElementById('msg-title').textContent='GAME OVER';
    document.getElementById('msg-score').textContent='Puntos: '+score;
    document.getElementById('msg').style.display='block';
  }
}
function drop(){if(!collides(piece.x,piece.y+1,piece.shape))piece.y++;else lock();dropCounter=0;}
function hardDrop(){while(!collides(piece.x,piece.y+1,piece.shape))piece.y++;lock();dropCounter=0;}
function move(d){if(!collides(piece.x+d,piece.y,piece.shape))piece.x+=d;}
function rotatePiece(){
  var r=rotate(piece.shape);
  if(!collides(piece.x,piece.y,r))piece.shape=r;
  else if(!collides(piece.x+1,piece.y,r)){piece.x++;piece.shape=r;}
  else if(!collides(piece.x-1,piece.y,r)){piece.x--;piece.shape=r;}
}
function getInterval(){return Math.max(100,1000-(level-1)*90);}
function loop(ts){
  ts=ts||0;var dt=ts-lastTime;lastTime=ts;
  dropCounter+=dt;
  if(dropCounter>getInterval())drop();
  drawBoard();drawGhost();drawPiece();
  raf=requestAnimationFrame(loop);
}
function startGame(){
  board=newBoard();piece=randPiece();nextPiece=randPiece();
  score=0;level=1;lines=0;gameOver=false;paused=false;
  sessionScore=0;sessionLines=0;totalPieces=0;dropCounter=0;lastTime=0;
  document.getElementById('score').textContent='0';
  document.getElementById('level').textContent='1';
  document.getElementById('lines').textContent='0';
  document.getElementById('msg').style.display='none';
  drawNext();
  postScore({event:'game_start'});
  if(raf)cancelAnimationFrame(raf);
  raf=requestAnimationFrame(loop);
}
document.addEventListener('keydown',function(e){
  if(gameOver)return;
  if(e.key==='p'||e.key==='P'){
    paused=!paused;
    if(!paused){lastTime=performance.now();raf=requestAnimationFrame(loop);}
    else cancelAnimationFrame(raf);
    return;
  }
  if(paused)return;
  if(e.key==='ArrowLeft')move(-1);
  else if(e.key==='ArrowRight')move(1);
  else if(e.key==='ArrowDown')drop();
  else if(e.key==='ArrowUp'||e.key==='z'||e.key==='Z')rotatePiece();
  else if(e.key===' '){e.preventDefault();hardDrop();}
});
window.onload=startGame;
</script>
</body>
</html>
HTMLEOF

# ── backend/Dockerfile ────────────────────────────────────────────────────────
cat > "$PROJECT_DIR/backend/Dockerfile" << 'EOF'
FROM prom/prometheus:v2.53.1
COPY prometheus/prometheus.yml /etc/prometheus/prometheus.yml
EOF

# ── backend/prometheus/prometheus.yml ────────────────────────────────────────
cat > "$PROJECT_DIR/backend/prometheus/prometheus.yml" << 'EOF'
global:
  scrape_interval: 5s
  evaluation_interval: 5s

scrape_configs:
  - job_name: "tetris-frontend"
    metrics_path: "/metrics"
    static_configs:
      - targets: ["frontend:5000"]
  - job_name: "prometheus"
    static_configs:
      - targets: ["prometheus:9090"]
  - job_name: "node-exporter"
    static_configs:
      - targets: ["node-exporter:9100"]
  - job_name: "cadvisor"
    static_configs:
      - targets: ["cadvisor:8080"]
EOF

# ── backend/grafana/provisioning/datasources/prometheus.yml ──────────────────
cat > "$PROJECT_DIR/backend/grafana/provisioning/datasources/prometheus.yml" << 'EOF'
apiVersion: 1
datasources:
  - name: Prometheus
    type: prometheus
    access: proxy
    url: http://prometheus:9090
    isDefault: true
    editable: false
EOF

# ── backend/grafana/provisioning/dashboards/dashboards.yml ───────────────────
cat > "$PROJECT_DIR/backend/grafana/provisioning/dashboards/dashboards.yml" << 'EOF'
apiVersion: 1
providers:
  - name: Monitoreo
    folder: Monitoreo
    type: file
    options:
      path: /var/lib/grafana/dashboards
EOF

# ── backend/grafana/dashboards/tetris.json ────────────────────────────────────
cat > "$PROJECT_DIR/backend/grafana/dashboards/tetris.json" << 'EOF'
{
  "title": "Tetris Estadisticas",
  "uid": "tetris-dashboard",
  "version": 1,
  "schemaVersion": 36,
  "refresh": "5s",
  "panels": [
    {"id":1,"type":"stat","title":"Partidas iniciadas","gridPos":{"h":4,"w":4,"x":0,"y":0},"targets":[{"expr":"tetris_games_started_total","refId":"A"}],"fieldConfig":{"defaults":{"color":{"mode":"thresholds"},"thresholds":{"steps":[{"color":"green","value":null}]}}}},
    {"id":2,"type":"stat","title":"Partidas terminadas","gridPos":{"h":4,"w":4,"x":4,"y":0},"targets":[{"expr":"tetris_games_over_total","refId":"A"}],"fieldConfig":{"defaults":{"color":{"mode":"thresholds"},"thresholds":{"steps":[{"color":"red","value":null}]}}}},
    {"id":3,"type":"stat","title":"Puntuacion total","gridPos":{"h":4,"w":4,"x":8,"y":0},"targets":[{"expr":"tetris_score_total","refId":"A"}],"fieldConfig":{"defaults":{"color":{"mode":"thresholds"},"thresholds":{"steps":[{"color":"blue","value":null}]}}}},
    {"id":4,"type":"stat","title":"Lineas eliminadas","gridPos":{"h":4,"w":4,"x":12,"y":0},"targets":[{"expr":"tetris_lines_cleared_total","refId":"A"}],"fieldConfig":{"defaults":{"color":{"mode":"thresholds"},"thresholds":{"steps":[{"color":"purple","value":null}]}}}},
    {"id":5,"type":"stat","title":"Piezas colocadas","gridPos":{"h":4,"w":4,"x":16,"y":0},"targets":[{"expr":"tetris_pieces_placed_total","refId":"A"}],"fieldConfig":{"defaults":{"color":{"mode":"thresholds"},"thresholds":{"steps":[{"color":"orange","value":null}]}}}},
    {"id":6,"type":"stat","title":"Nivel maximo","gridPos":{"h":4,"w":4,"x":20,"y":0},"targets":[{"expr":"tetris_level_reached","refId":"A"}],"fieldConfig":{"defaults":{"color":{"mode":"thresholds"},"thresholds":{"steps":[{"color":"yellow","value":null}]}}}},
    {"id":7,"type":"timeseries","title":"Latencia p95","gridPos":{"h":8,"w":12,"x":0,"y":4},"targets":[{"expr":"histogram_quantile(0.95, rate(tetris_request_latency_seconds_bucket[1m]))","legendFormat":"p95","refId":"A"}]},
    {"id":8,"type":"timeseries","title":"Visitas por segundo","gridPos":{"h":8,"w":12,"x":12,"y":4},"targets":[{"expr":"rate(tetris_page_visits_total[1m])","legendFormat":"{{path}}","refId":"A"}]}
  ]
}
EOF

# ── docker-compose.yml ────────────────────────────────────────────────────────
cat > "$PROJECT_DIR/docker-compose.yml" << 'EOF'
services:
  frontend:
    build:
      context: ./frontend
    container_name: tetris-frontend
    ports:
      - "8300:5000"
    restart: unless-stopped

  prometheus:
    build:
      context: ./backend
    container_name: tetris-prometheus
    ports:
      - "9095:9090"
    depends_on:
      - frontend
      - node-exporter
      - cadvisor
    restart: unless-stopped

  grafana:
    image: grafana/grafana:11.1.0
    container_name: tetris-grafana
    ports:
      - "3001:3000"
    environment:
      GF_SECURITY_ADMIN_USER: danielmontiel
      GF_SECURITY_ADMIN_PASSWORD: root
      GF_USERS_ALLOW_SIGN_UP: "false"
    volumes:
      - grafana-data:/var/lib/grafana
      - ./backend/grafana/provisioning:/etc/grafana/provisioning:ro
      - ./backend/grafana/dashboards:/var/lib/grafana/dashboards:ro
    depends_on:
      - prometheus
    restart: unless-stopped

  node-exporter:
    image: prom/node-exporter:v1.8.1
    container_name: tetris-node-exporter
    command:
      - "--path.rootfs=/host"
    pid: host
    volumes:
      - "/:/host:ro,rslave"
    restart: unless-stopped

  cadvisor:
    image: gcr.io/cadvisor/cadvisor:v0.49.1
    container_name: tetris-cadvisor
    privileged: true
    volumes:
      - "/:/rootfs:ro"
      - "/var/run:/var/run:ro"
      - "/sys:/sys:ro"
      - "/var/lib/docker/:/var/lib/docker:ro"
    restart: unless-stopped

volumes:
  grafana-data:
EOF

# --- Permisos ---
chown -R ec2-user:ec2-user "$PROJECT_DIR"

# --- Lanzar con docker compose ---
echo "=== Lanzando docker compose $(date) ==="
cd "$PROJECT_DIR"
docker compose up --build -d

echo "=== Despliegue completado $(date) ==="
PUBLIC_IP=$(curl -s http://169.254.169.254/latest/meta-data/public-ipv4)
echo "Tetris:     http://$PUBLIC_IP:8300"
echo "Grafana:    http://$PUBLIC_IP:3001"
echo "Prometheus: http://$PUBLIC_IP:9095"
