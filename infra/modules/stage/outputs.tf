output "load_balancer_dns" {
  value = module.service.load_balancer_dns
}

output "vpc_id" {
  value = module.network.vpc_id
}
