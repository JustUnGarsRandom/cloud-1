variable "instance_type" {
  type        = string
  description = "EC2 instance type"
  default     = "t3.micro"
}

variable "hosts_names" {
  type        = list(string)
  description = "DNS that has been set in Cloudflare"
  default     = ["cloud.alegrix.fr", "cloud2.alegrix.fr"]
}

variable "ssh_ips" {
  type        = list(string)
  description = "Ips for the ssh connection"
  default     = ["81.255.67.28/32"]
}
