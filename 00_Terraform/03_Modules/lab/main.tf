locals {
  nodes = { web01 = 1536, web02 = 1024 }
}

module "node" {
  source     = "./modules/node"
  for_each   = local.nodes
  name       = each.key
  memory_mib = each.value
}
