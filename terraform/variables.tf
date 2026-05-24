variable "aws_region" {
  description = "AWS region donde se desplegará la infraestructura"
  type        = string
  default     = "us-east-1"
}

variable "instance_type" {
  description = "Tipo de instancia EC2"
  type        = string
  default     = "t2.medium"
}

variable "key_name" {
  description = "Nombre del key pair en AWS EC2"
  type        = string
  default     = "vockey"
}

variable "project_name" {
  description = "Nombre del proyecto (usado para tags y nombres de recursos)"
  type        = string
  default     = "tetris-telematica"
}

variable "tetris_port" {
  description = "Puerto del juego Tetris (Flask)"
  type        = number
  default     = 8300
}

variable "grafana_port" {
  description = "Puerto de Grafana"
  type        = number
  default     = 3001
}

variable "prometheus_port" {
  description = "Puerto de Prometheus"
  type        = number
  default     = 9095
}
