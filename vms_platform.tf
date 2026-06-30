###vm web vars

#variable "vm_web_name" {
#  type    = string
#  default = "netology-develop-platform-web"
#}
variable "vm_web_platform_id" {
  type    = string
  default = "standard-v3"
}
#variable "vm_web_cores" {
#  type    = number
#  default = 2
#}
#variable "vm_web_memory" {
#  type    = number
#  default = 1
#}
#variable "vm_web_core_fraction" {
#  type    = number
#  default = 20
#}
variable "vm_web_image_family" {
  type    = string
  default = "ubuntu-2004-lts"
}

###vm db vars

#variable "vm_db_name" {
#  type    = string
#  default = "netology-develop-platform-db"
#}
variable "vm_db_platform_id" {
  type    = string
  default = "standard-v3"
}
#variable "vm_db_cores" {
#  type    = number
#  default = 2
#}
#variable "vm_db_memory" {
#  type    = number
#  default = 2
#}
#variable "vm_db_core_fraction" {
#  type    = number
#  default = 20
#}
variable "vm_db_image_family" {
  type    = string
  default = "ubuntu-2004-lts"
}
variable "vm_db_zone" {
  type    = string
  default = "ru-central1-b"
}

###vm name parts

variable "vm_name_prefix" {
  type    = string
  default = "netology"
}
variable "vm_name_env" {
  type    = string
  default = "develop"
}
variable "vm_web_role" {
  type    = string
  default = "web"
}
variable "vm_db_role" {
  type    = string
  default = "db"
}

###vms resources map

variable "vms_resources" {
  type = map(object({
    cores         = number
    memory        = number
    core_fraction = number
  }))
  default = {
    web = {
      cores         = 2
      memory        = 1
      core_fraction = 20
    }
    db = {
      cores         = 2
      memory        = 2
      core_fraction = 20
    }
  }
}

###common metadata map

variable "metadata" {
  type    = map(string)
  default = {}
}