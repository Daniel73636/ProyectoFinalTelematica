provider "aws" {
  region = var.aws_region
}

# ── AMI más reciente de Amazon Linux 2023 ────────────────────────────────────
data "aws_ami" "amazon_linux_2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }
  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
  filter {
    name   = "root-device-type"
    values = ["ebs"]
  }
}

# ── Security Group ────────────────────────────────────────────────────────────
resource "aws_security_group" "tetris_sg" {
  name        = "${var.project_name}-sg"
  description = "SG para Tetris + Prometheus + Grafana"

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  ingress {
    description = "Tetris Web App"
    from_port   = var.tetris_port
    to_port     = var.tetris_port
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  ingress {
    description = "Grafana"
    from_port   = var.grafana_port
    to_port     = var.grafana_port
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  ingress {
    description = "Prometheus"
    from_port   = var.prometheus_port
    to_port     = var.prometheus_port
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name    = "${var.project_name}-sg"
    Project = var.project_name
  }
}

# ── EC2 Instance ──────────────────────────────────────────────────────────────
resource "aws_instance" "tetris_server" {
  ami                         = data.aws_ami.amazon_linux_2023.id
  instance_type               = var.instance_type
  key_name                    = var.key_name
  vpc_security_group_ids      = [aws_security_group.tetris_sg.id]
  associate_public_ip_address = true

  root_block_device {
    volume_size           = 30
    volume_type           = "gp3"
    delete_on_termination = true
  }

  # gzip + base64: el script es ~19KB, supera el límite de 16KB de EC2.
  # base64gzip() comprime primero y EC2 descomprime automáticamente al arrancar.
  user_data_base64 = base64gzip(file("${path.module}/user_data.sh"))

  tags = {
    Name    = "${var.project_name}-server"
    Project = var.project_name
  }
}
