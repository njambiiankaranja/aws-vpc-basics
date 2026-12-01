output "web_public_ip" {
  description = "Public address of the web server"
  value       = aws_instance.web.public_ip
}

output "web_private_ip" {
  description = "Private address of the web server"
  value       = aws_instance.web.private_ip
}

output "private_server_ip" {
  description = "Private address of the private server"
  value       = aws_instance.private.private_ip
}

output "web_instance_id" {
  description = "Instance ID, used to open a Session Manager shell"
  value       = aws_instance.web.id
}