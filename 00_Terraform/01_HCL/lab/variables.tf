variable "name" {
  type    = string
  default = "web01"
}

variable "memory_mib" {
  type    = number
  default = 1536
  validation {
    condition     = var.memory_mib >= 1024 && var.memory_mib <= 2048
    error_message = "메모리는 1024~2048 MiB 범위여야 합니다."
  }
}

variable "tags" {
  type    = map(string)
  default = { env = "local" }
}
