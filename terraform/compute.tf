data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical / Ubuntu ID as AMI Publisher

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-20261129"]
  }
}

data "aws_key_pair" "ssh" {
  key_name = "test1-cloud"
}
