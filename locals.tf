locals {
  vm_web_name = "${var.vm_name_prefix}-${var.vm_name_env}-platform-${var.vm_web_role}"
  vm_db_name  = "${var.vm_name_prefix}-${var.vm_name_env}-platform-${var.vm_db_role}"

  metadata = {
    serial-port-enable = 1
    ssh-keys           = "ubuntu:${var.vms_ssh_root_key}"
  }
}