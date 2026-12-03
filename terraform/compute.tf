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

resource "aws_instance" "cloud" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = "t3.micro"
  key_name               = data.aws_key_pair.ssh.key_name
  vpc_security_group_ids = [aws_security_group.web.id]

  tags = {
    Name = "cloud.alegrix.fr"
  }
}
