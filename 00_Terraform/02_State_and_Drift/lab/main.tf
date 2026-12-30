resource "local_file" "notice" {
  filename = "${path.module}/notice.txt"
  content  = "version 2\n"
}
