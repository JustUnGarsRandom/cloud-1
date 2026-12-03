output "ami_id" {
  value = data.aws_ami.ubuntu.id
}

output "ami_name" {
  value = data.aws_ami.ubuntu.name
}

output "cloud_public_ip" {
  value = { for name, instance in aws_instance.cloud : name => instance.public_ip }
}
