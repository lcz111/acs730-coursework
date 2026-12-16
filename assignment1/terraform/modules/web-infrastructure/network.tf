

data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  name = "${var.project}-${var.owner}-${var.environment}"


  # Calculate subnet availability zones from the data source.
  public_subnets = {
    for key, cfg in var.public_subnets : key => {
      cidr_block        = cfg.cidr_block
      availability_zone = data.aws_availability_zones.available.names[cfg.az_index]
    }
  }

  common_tags = {
    Managed     = "terraform"
    Course      = "ACS730"
    Assignment  = "assignment1"
    Owner       = var.owner
    Environment = var.environment
  }
}



resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = merge(local.common_tags, { Name = "${local.name}-vpc" })
}

resource "aws_subnet" "public" {
  for_each = local.public_subnets

  vpc_id                  = aws_vpc.main.id
  cidr_block              = each.value.cidr_block
  availability_zone       = each.value.availability_zone
  map_public_ip_on_launch = var.map_public_ip_on_launch

  tags = merge(local.common_tags, { Name = "${local.name}-public-${each.key}" })
}



resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = merge(local.common_tags, { Name = "${local.name}-igw" })
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = merge(local.common_tags, { Name = "${local.name}-public-rt" })
}

resource "aws_route_table_association" "public" {
  for_each = aws_subnet.public

  subnet_id      = each.value.id
  route_table_id = aws_route_table.public.id
}

# Security exception: outbound internet access is required for SSM
# and package repositories in the Academy lab environment.
# Final Project restricts outbound traffic to TCP ports 80 and 443.
# Production alternative: VPC endpoints and controlled egress proxy.
#tfsec:ignore:aws-ec2-no-public-egress-sgr
resource "aws_security_group" "web" {
  name        = "${local.name}-web"
  description = "Web ingress for ACS730 ${var.environment}"
  vpc_id      = aws_vpc.main.id

  dynamic "ingress" {
    for_each = var.ingress_rules

    content {
      description = ingress.value.description
      from_port   = ingress.value.port
      to_port     = ingress.value.port
      protocol    = "tcp"
      cidr_blocks = ingress.value.cidr_blocks
    }
  }

  dynamic "egress" {
    for_each = var.restrict_egress ? [80, 443] : []

    content {
      description = "Outbound HTTP or HTTPS for package repositories and AWS services"
      from_port   = egress.value
      to_port     = egress.value
      protocol    = "tcp"
      cidr_blocks = ["0.0.0.0/0"]
    }
  }

  dynamic "egress" {
    for_each = var.restrict_egress ? [] : [1]

    content {
      description = "All outbound - legacy environment compatibility"
      from_port   = 0
      to_port     = 0
      protocol    = "-1"
      cidr_blocks = ["0.0.0.0/0"]
    }
  }

  tags = merge(local.common_tags, { Name = "${local.name}-web-sg" })
}
