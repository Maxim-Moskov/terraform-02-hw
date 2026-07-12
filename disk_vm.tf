# 3 одинаковых диска по 1 ГБ через count
resource "yandex_compute_disk" "storage" {
  count = 3
  name  = "storage-disk-${count.index + 1}"
  size  = 1
  zone  = var.default_zone
}

# Одиночная ВМ storage (без count/for_each — они запрещены по заданию)
resource "yandex_compute_instance" "storage" {
  name        = "storage"
  platform_id = "standard-v3"
  zone        = var.default_zone

  resources {
    cores         = 2
    memory        = 1
    core_fraction = 20
  }
  boot_disk {
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.image_id
    }
  }

  # Динамическое подключение всех созданных дисков
  dynamic "secondary_disk" {
    for_each = yandex_compute_disk.storage
    content {
      disk_id = secondary_disk.value.id
    }
  }

  scheduling_policy {
    preemptible = true
  }
  network_interface {
    subnet_id          = yandex_vpc_subnet.develop.id
    nat                = true
    security_group_ids = [yandex_vpc_security_group.example.id]
  }

  metadata = local.metadata
}
