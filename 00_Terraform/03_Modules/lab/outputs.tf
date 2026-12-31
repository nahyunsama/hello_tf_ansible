output "specs" {
  value = { for key, node in module.node : key => node.spec }
}
