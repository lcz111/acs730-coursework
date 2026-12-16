output "environment" {
  value = module.web.environment
}

output "vpc_id" {
  value = module.web.vpc_id
}

output "instance_ids" {
  value = module.web.instance_ids
}

output "backend_public_ips" {
  value = module.web.web_public_ips
}

output "backend_urls" {
  value = module.web.web_urls
}

output "security_group_id" {
  value = module.web.security_group_id
}

output "cloudwatch_alarm_name" {
  value = module.web.cloudwatch_alarm_name
}
