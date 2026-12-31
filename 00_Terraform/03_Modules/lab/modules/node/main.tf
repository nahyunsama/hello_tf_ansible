locals {
  spec = {
    name       = "lab-${var.name}"
    memory_mib = var.memory_mib
    memory_gib = var.memory_mib / 1024
    tags       = merge(var.tags, { managed_by = "terraform" })

  }
}

resource "terraform_data" "spec" {
  input = local.spec
}
