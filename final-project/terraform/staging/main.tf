module "web" {
  source = "../../../assignment1/terraform/modules/web-infrastructure"

  project     = "acs730-final"
  owner       = "chengzeli"
  environment = "staging"

  vpc_cidr = "10.51.0.0/16"

  public_subnets = {
    a = {
      cidr_block = "10.51.1.0/24"
      az_index   = 0
    }
    b = {
      cidr_block = "10.51.2.0/24"
      az_index   = 1
    }
  }

  instance_type        = "t3.micro"
  instance_count       = 1
  iam_instance_profile = "LabInstanceProfile"

  ingress_rules = [
    {
      description = "HTTP from workstation only"
      port        = 80
      cidr_blocks = ["44.200.67.209/32"]
    }
  ]

  map_public_ip_on_launch = false
  restrict_egress         = true

  create_artifact_bucket  = false
  enable_cloudwatch_alarm = true
  ssm_parameter_name      = "/acs730/final-project/app-config"
}
