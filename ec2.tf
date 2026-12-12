data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default_public" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }

  filter {
    name   = "default-for-az"
    values = ["true"]
  }
}

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"]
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

resource "tls_private_key" "builder_key" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

resource "aws_key_pair" "builder_key" {
  key_name   = "builder-key"
  public_key = tls_private_key.builder_key.public_key_openssh
}

resource "local_file" "private_key_pem" {
  content         = tls_private_key.builder_key.private_key_pem
  filename        = "${path.module}/builder-key.pem"
  file_permission = "0400"
}

resource "aws_security_group" "builder_sg" {
  name        = "builder-sg"
  description = "Allow SSH (22) and Flask app (5000)"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "SSH access"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "Flask application port"
    from_port   = 5000
    to_port     = 5000
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "Allow all outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "builder-sg"
  }
}

resource "aws_instance" "builder" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = "t3.medium"
  subnet_id                   = data.aws_subnets.default_public.ids[0]
  key_name                    = aws_key_pair.builder_key.key_name
  vpc_security_group_ids      = [aws_security_group.builder_sg.id]
  associate_public_ip_address = true

  tags = {
    Name = "builder"
  }
}

output "builder_public_ip" {
  description = "Public IPv4 address of the builder EC2 instance"
  value       = aws_instance.builder.public_ip
}

output "builder_key_path" {
  description = "Local filesystem path to the generated SSH private key"
  value       = local_file.private_key_pem.filename
  sensitive   = true
}

output "builder_sg_id" {
  description = "ID of the Security Group attached to builder"
  value       = aws_security_group.builder_sg.id
}