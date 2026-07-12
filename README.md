# Домашнее задание к занятию «Управляющие конструкции в коде Terraform» - Моськов Максим

Выполнял на локальной ВМ (VirtualBox, Debian 12), Terraform `1.12.2`. Ресурсы создавались в Yandex Cloud. Все скриншоты — в каталоге `img/`.

## Окружение и подготовка

- Terraform `1.12.2` (удовлетворяет `~>1.12.0`).
- Провайдер `yandex-cloud/yandex` качается через зеркало Yandex (`~/.terraformrc`, `network_mirror`).
- Исходный проект `03/src` был настроен на авторизацию по OAuth-токену (`token`). Так как мой аккаунт федеративный (OAuth-токен для CLI не выдаётся), я переключил провайдер на авторизацию **сервисным аккаунтом** через `service_account_key_file` (файл `key.json` сервисного аккаунта `terraform-sa` с ролью `editor`). Переменную `token` убрал.
- Секреты (`key.json`, `personal.auto.tfvars`) добавлены в `.gitignore` и в репозиторий не попадают.
- Все ВМ — прерываемые (`preemptible = true`), для экономии гранта.

Итоговый `providers.tf`:

```hcl
terraform {
  required_providers {
    yandex = {
      source = "yandex-cloud/yandex"
    }
    local = {
      source = "hashicorp/local"
    }
  }
  required_version = "~>1.12.0"
}

provider "yandex" {
  cloud_id                 = var.cloud_id
  folder_id                = var.folder_id
  zone                     = var.default_zone
  service_account_key_file = var.service_account_key_file
}
```

---

## Задание 1

Изучил проект, инициализировал и применил код. Созданы сеть `develop`, подсеть `develop` и группа безопасности `example_dynamic` (описана в `security.tf` через `dynamic`-блоки ingress/egress).

```bash
terraform init
terraform validate
terraform apply
```

Результат — `Apply complete! Resources: 3 added`. Входящие правила группы безопасности в консоли Yandex Cloud (ssh:22, http:80, https:443):

![Входящие правила группы безопасности](img/01-task1-security-group.png)

---

## Задание 2

### 2.1 — `count-vm.tf`: две одинаковые ВМ через `count`

Описал две одинаковые ВМ `web-1` и `web-2` (именно `-1`/`-2`, не `-0`/`-1`) с помощью мета-аргумента `count`. Имя формируется как `web-${count.index + 1}`. Назначил ВМ группу безопасности из Задания 1 через `security_group_ids` в блоке `network_interface`. Также здесь реализован пункт 2.3 — через `depends_on` эти ВМ создаются **после** ВМ баз данных.

```hcl
resource "yandex_compute_instance" "web" {
  count       = 2
  name        = "web-${count.index + 1}"
  platform_id = "standard-v3"
  zone        = var.default_zone

  depends_on = [yandex_compute_instance.db]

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
```

### 2.2 — `for_each-vm.tf`: две разные ВМ через `for_each`

Описал две ВМ баз данных `main` и `replica`, **разные** по cpu/ram/disk, через `for_each` и одну общую переменную-список объектов `each_vm`. Список преобразуется в map (`{ for vm in var.each_vm : vm.vm_name => vm }`), т.к. `for_each` работает с map/set.

```hcl
variable "each_vm" {
  type = list(object({
    vm_name     = string
    cpu         = number
    ram         = number
    disk_volume = number
  }))
  default = [
    { vm_name = "main", cpu = 2, ram = 2, disk_volume = 15 },
    { vm_name = "replica", cpu = 4, ram = 4, disk_volume = 20 }
  ]
}

resource "yandex_compute_instance" "db" {
  for_each    = { for vm in var.each_vm : vm.vm_name => vm }
  name        = each.value.vm_name
  platform_id = "standard-v3"
  zone        = var.default_zone

  resources {
    cores         = each.value.cpu
    memory        = each.value.ram
    core_fraction = 20
  }
  boot_disk {
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.image_id
      size     = each.value.disk_volume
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
```

### 2.4 — ssh-ключ через функцию `file()`

В `locals.tf` считал публичный ssh-ключ функцией `file()` и собрал общий блок `metadata`, который переиспользуется во всех ВМ:

```hcl
locals {
  ssh_key = file("~/.ssh/id_rsa.pub")

  metadata = {
    serial-port-enable = 1
    ssh-keys           = "ubuntu:${local.ssh_key}"
  }
}
```

### Применение

`terraform plan` показал `Plan: 4 to add` с корректными именами (`web-1`, `web-2`, `main`, `replica`), разными ресурсами у db-ВМ и назначенной группой безопасности у всех ВМ:

![plan — 4 to add](img/02-task2-plan.png)

![apply complete](img/03-task2-apply.png)

По зависимости (2.3): в выводе `apply` ВМ `db` (main, replica) создаются первыми, а `web-1`/`web-2` — после них, благодаря `depends_on`.

---

## Задание 3

В файле `disk_vm.tf` создал 3 одинаковых диска по 1 ГБ через `count`, и **одиночную** ВМ `storage` (без `count`/`for_each` — они запрещены по условию), к которой диски подключаются через блок `dynamic "secondary_disk"` с `for_each`.

```hcl
resource "yandex_compute_disk" "storage" {
  count = 3
  name  = "storage-disk-${count.index + 1}"
  size  = 1
  zone  = var.default_zone
}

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
```

`dynamic "secondary_disk"` итерируется по списку из трёх дисков и генерирует три блока подключения. Результат — `Apply complete! Resources: 4 added` (3 диска + ВМ storage):

![plan — 4 to add](img/04-task3-plan.png)

![apply complete](img/05-task3-apply.png)

---

## Задание 4

В файле `ansible.tf` сгенерировал inventory-файл для ansible функцией `templatefile()` и файлом-шаблоном `hosts.tftpl` (за основу взят шаблон из демонстрации к лекции, расширен до трёх групп).

Файл-шаблон `hosts.tftpl` — три группы, динамический (цикл `%{ for ... }` обработает любое число ВМ), с полями `ansible_host` (внешний IP) и `fqdn`:

```hcl
[webservers]
%{~ for vm in webservers ~}
${vm.name} ansible_host=${vm.network_interface[0].nat_ip_address} fqdn=${vm.fqdn}
%{ endfor ~}
[databases]
%{~ for vm in databases ~}
${vm.name} ansible_host=${vm.network_interface[0].nat_ip_address} fqdn=${vm.fqdn}
%{ endfor ~}
[storage]
%{~ for vm in storage ~}
${vm.name} ansible_host=${vm.network_interface[0].nat_ip_address} fqdn=${vm.fqdn}
%{ endfor ~}
```

`ansible.tf` — рендер шаблона с передачей всех 5 ВМ из заданий 2.1, 2.2 и 3.2:

```hcl
resource "local_file" "ansible_inventory" {
  content = templatefile("${path.module}/hosts.tftpl", {
    webservers = yandex_compute_instance.web
    databases  = values(yandex_compute_instance.db)
    storage    = [yandex_compute_instance.storage]
  })
  filename = "${path.module}/inventory.ini"
}
```

Передача данных: `web` (ресурс с `count`) — уже список; `db` (ресурс с `for_each`) — map, беру `values()`; одиночную `storage` оборачиваю в список `[...]`, чтобы шаблон итерировался единообразно. Итого 2 + 2 + 1 = 5 ВМ, три группы.

Получившийся `inventory.ini` содержит три группы, у каждой ВМ имя, внешний IP и fqdn:

```
[webservers]
web-1 ansible_host=158.160.47.129 fqdn=fhmncs2qfdjqv2mhjeg4.auto.internal
web-2 ansible_host=158.160.42.223 fqdn=fhmjlm5hh5lt78lemfin.auto.internal
[databases]
main ansible_host=158.160.46.12 fqdn=fhm7bkkjke1cboao5uov.auto.internal
replica ansible_host=158.160.44.225 fqdn=fhmsfonp5iqlndouasl2.auto.internal
[storage]
storage ansible_host=62.84.118.14 fqdn=fhm94m0r1nbkln94kfks.auto.internal
```

![inventory.ini](img/06-task4-inventory.png)

---

## Удаление ресурсов

После сдачи все созданные ресурсы удалены командой `terraform destroy`, чтобы не расходовать грант.

## Итог

Выполнены все обязательные задания (1–4): применение готового проекта с группой безопасности, создание ВМ через `count` (web-1/web-2) и `for_each` (main/replica) с зависимостью между ними, чтение ssh-ключа функцией `file()`, диски через `count` и их подключение к одиночной ВМ через `dynamic "secondary_disk"`, а также генерация динамического ansible-inventory на три группы через `templatefile()`.
