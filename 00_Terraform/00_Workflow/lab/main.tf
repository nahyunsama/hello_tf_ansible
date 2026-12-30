resource "terraform_data" "greeting" {
  input = "hello, IaC"
}

output "message" {
  value = terraform_data.greeting.output
}
