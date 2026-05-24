# Tetris Web con Monitoreo — Flask + Prometheus + Grafana

Juego de **Tetris completo en el navegador** con un stack de monitoreo automático. Este proyecto ha sido diseñado para ser aprovisionado y desplegado de forma **100% automática en AWS usando Terraform**.

---

## 🚀 Despliegue Automático en AWS
> [!NOTE]
> **Guía de evaluación para el Prof. Leonardo Betancur Agudelo**
> 
> La infraestructura ha sido configurada para desplegarse de manera totalmente autónoma en la región **`us-east-1`** (Norte de Virginia) para que sea compatible nativamente con el Key Pair predeterminado (`vockey`) y las credenciales temporales de **AWS Academy (Learner Labs / voclabs)**.

### 🏗️ Arquitectura Desplegada en la Nube
El aprovisionamiento de Terraform consta de:
* **Instancia EC2 (`t2.medium`):** Con un disco de **30 GB (gp3)** para dar soporte de rendimiento a los servicios.
* **Security Group:** Configurado de forma segura para exponer únicamente los puertos necesarios:
  * `8300` ➔ Aplicación Web de Tetris (Flask).
  * `3001` ➔ Dashboard de Grafana.
  * `9095` ➔ Prometheus.
  * `22` ➔ AccesoSSH para administración.
* **User Data Autónomo:** Script Bash que inicializa el sistema, instala Docker/Docker Compose v2, copia todo el código de la aplicación y levanta los 5 contenedores en segundo plano. **¡No se requiere ninguna configuración manual tras el despliegue!**

---

### 📦 Instrucciones para Desplegar (Paso a Paso)

#### 1. Configurar las Credenciales de AWS
Asegúrese de configurar sus credenciales temporales de AWS Academy o cuenta estándar como variables de entorno en su consola (PowerShell o Bash). Por ejemplo en PowerShell:
```powershell
$env:AWS_ACCESS_KEY_ID="TU_ACCESS_KEY"
$env:AWS_SECRET_ACCESS_KEY="TU_SECRET_KEY"
$env:AWS_SESSION_TOKEN="TU_SESSION_TOKEN"
$env:AWS_DEFAULT_REGION="us-east-1"
```

#### 2. Inicializar y Aplicar la Infraestructura
Navegue al directorio de Terraform y ejecute los comandos:
```bash
cd terraform
terraform init
terraform apply -auto-approve
```

#### 3. Verificación de Outputs
Al finalizar el aprovisionamiento de recursos (toma ~15-20 segundos), Terraform imprimirá en pantalla las direcciones exactas de acceso:
```text
Outputs:
  instance_public_ip = "98.83.26.239"
  tetris_url         = "http://98.83.26.239:8300"
  grafana_url        = "http://98.83.26.239:3001"
  prometheus_url     = "http://98.83.26.239:9095"
  ssh_command        = "ssh -i vockey.pem ec2-user@98.83.26.239"
```

> [!IMPORTANT]
> **Tiempo de Arranque Inicial:** Una vez que Terraform finaliza, la instancia EC2 tardará entre **5 y 8 minutos** en instalar Docker, compilar el juego y levantar los servicios por primera vez. Puede monitorear la instalación conectándose por SSH y ejecutando:
> `sudo tail -f /var/log/user-data.log`

---

### 🛑 Limpieza de Recursos
Para eliminar por completo todos los recursos creados en AWS y evitar cobros imprevistos:
```bash
terraform destroy -auto-approve
```

---

## 📂 Estructura del Código Local

```text
ProyectoFinalTelematica/
├── docker-compose.yml
├── frontend/
│   ├── app.py              ← Flask: sirve el juego y expone /metrics
│   ├── Dockerfile
│   ├── requirements.txt
│   └── templates/
│       └── index.html      ← Juego Tetris (HTML + Canvas + JS puro)
└── backend/
    ├── Dockerfile
    ├── prometheus/
    │   └── prometheus.yml
    └── grafana/
        ├── dashboards/
        │   └── tetris.json
        └── provisioning/
            ├── dashboards/
            │   └── dashboards.yml
            └── datasources/
                └── prometheus.yml
```

## Servicios

| Servicio       | Descripción                                            |
|----------------|--------------------------------------------------------|
| `frontend`     | Flask que sirve el juego + expone `/metrics`           |
| `prometheus`   | Recolecta métricas cada 5 s                            |
| `grafana`      | Dashboard automático con estadísticas del juego        |
| `node-exporter`| Métricas de CPU, memoria, disco y red del servidor     |
| `cadvisor`     | Métricas de CPU y memoria por contenedor               |

## Puertos

| URL                        | Qué hay ahí                          |
|----------------------------|--------------------------------------|
| `http://localhost`         | Juego de Tetris                      |
| `http://localhost:3000`    | Grafana (danielmontiel / root)           |
| `http://localhost:9090`    | Prometheus                           |
| `http://localhost/metrics` | Métricas en texto plano              |

## Cómo ejecutar

Desde la raíz del proyecto (`tetrisTF/`):

```bash
docker compose up --build -d
```

Luego abre `http://localhost` y empieza a jugar.
Grafana estará disponible en `http://localhost:3000` con el dashboard
**"Tetris — Estadísticas del Juego"** dentro de la carpeta `Monitoreo`.

## Métricas del juego

| Métrica                        | Tipo      | Descripción                            |
|--------------------------------|-----------|----------------------------------------|
| `tetris_games_started_total`   | Counter   | Partidas iniciadas                     |
| `tetris_games_over_total`      | Counter   | Partidas terminadas (game over)        |
| `tetris_score_total`           | Counter   | Puntuación acumulada de todas partidas |
| `tetris_lines_cleared_total`   | Counter   | Líneas eliminadas en total             |
| `tetris_pieces_placed_total`   | Counter   | Piezas colocadas en total              |
| `tetris_level_reached`         | Gauge     | Nivel más alto alcanzado               |
| `tetris_page_visits_total`     | Counter   | Visitas a la página del juego          |
| `tetris_request_latency_seconds`| Histogram| Latencia p95 de las peticiones         |

## Controles del juego

| Tecla         | Acción              |
|---------------|---------------------|
| `← →`         | Mover pieza         |
| `↑` o `Z`     | Rotar               |
| `↓`           | Bajar rápido        |
| `Espacio`     | Caída instantánea   |
| `C`           | Guardar pieza       |
| `P`           | Pausa               |

También funciona en móvil con los botones en pantalla.

## Comandos útiles

```bash
# Ver estado de servicios
docker compose ps

# Ver logs en tiempo real
docker compose logs -f

# Detener todo
docker compose down

# Detener y borrar volúmenes
docker compose down -v
```

## Notas

- El puerto `80` puede requerir permisos elevados. Si falla, cambia
  `"80:5000"` por `"8080:5000"` en `docker-compose.yml` y abre
  `http://localhost:8080`.
- En Linux, `node-exporter` necesita acceso a `/` del host (ya configurado).
- En Windows con Docker Desktop, `cadvisor` y `node-exporter` pueden mostrar
  métricas limitadas; el juego y Grafana funcionan igual.
