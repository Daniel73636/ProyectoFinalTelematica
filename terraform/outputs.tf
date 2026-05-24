output "instance_public_ip" {
  description = "IP pública de la instancia EC2"
  value       = aws_instance.tetris_server.public_ip
}

output "tetris_url" {
  description = "URL del juego de Tetris"
  value       = "http://${aws_instance.tetris_server.public_ip}:8300"
}

output "grafana_url" {
  description = "URL de Grafana (usuario: danielmontiel / contraseña: root)"
  value       = "http://${aws_instance.tetris_server.public_ip}:3001"
}

output "prometheus_url" {
  description = "URL de Prometheus"
  value       = "http://${aws_instance.tetris_server.public_ip}:9095"
}

output "ssh_command" {
  description = "Comando SSH para conectarse a la instancia"
  value       = "ssh -i vockey.pem ec2-user@${aws_instance.tetris_server.public_ip}"
}

output "setup_time_note" {
  description = "Nota sobre el tiempo de arranque"
  value       = "La app tarda ~8 minutos en estar lista después de 'terraform apply'. Revisa logs con: ssh -i vockey.pem ec2-user@${aws_instance.tetris_server.public_ip} 'sudo tail -f /var/log/user-data.log'"
}
