packer {
  required_plugins {
    amazon = {
      version = ">= 1.3.0"
      source  = "github.com/hashicorp/amazon"
    }

    ansible = {
      version = ">= 1.1.0"
      source  = "github.com/hashicorp/ansible"
    }
  }
}

locals {
  timestamp = formatdate("YYYYMMDDhhmmss", timestamp())
}

source "amazon-ebs" "webserver" {
  region        = "us-east-1"
  source_ami    = "ami-000d209a4fc9822c4"
  instance_type = "t3.micro"

  ami_name = "acs730-a2-golden-webserver-${local.timestamp}"

  vpc_id            = "vpc-0d87b3c5adb6f49d0"
  subnet_id         = "subnet-09c8a9a97c31f50e8"
  security_group_id = "sg-0a3f4e43389c4a91a"

  associate_public_ip_address = true
  iam_instance_profile        = "LabInstanceProfile"

  communicator  = "ssh"
  ssh_username  = "ec2-user"
  ssh_interface = "session_manager"
  ssh_timeout   = "10m"

  tags = {
    Name       = "acs730-a2-golden-webserver"
    Course     = "ACS730"
    Assignment = "assignment2"
    Role       = "golden-webserver"
    Managed    = "packer"
  }

  snapshot_tags = {
    Course     = "ACS730"
    Assignment = "assignment2"
    Managed    = "packer"
  }

  run_tags = {
    Name       = "acs730-a2-packer-builder"
    Course     = "ACS730"
    Assignment = "assignment2"
    Role       = "packer-builder"
  }
}

build {
  sources = ["source.amazon-ebs.webserver"]

  provisioner "ansible" {
    playbook_file = "${path.root}/packer-playbook.yml"
    user          = "ec2-user"
    use_proxy     = true

    ansible_env_vars = [
      "ANSIBLE_ROLES_PATH=${path.root}/../ansible/roles"
    ]
  }
}
