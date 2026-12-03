output "ami_id" {
  value = data.aws_ami.ubuntu.id
}

output "ami_name" {
  value = data.aws_ami.ubuntu.name
}

output "cloud_public_ip" {
  value = resource.aws_instance.cloud.public_ip
}
