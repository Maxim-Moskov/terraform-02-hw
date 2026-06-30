# Домашнее задание к занятию «Основы Terraform. Yandex Cloud» - Моськов Максим

Выполнял на локальной виртуальной машине (VirtualBox, Debian 12), Terraform `1.12.2`. Ресурсы создавались в Yandex Cloud. Все скриншоты — в каталоге `img/`.

## Окружение и подготовка

- Terraform `1.12.2` (версия удовлетворяет `~>1.12.0` из `providers.tf`).
- Провайдер `yandex-cloud/yandex` качается через зеркало Yandex (в `~/.terraformrc` настроен `network_mirror`), т.к. из Казахстана прямой доступ к реестру нестабилен.
- Авторизация Terraform — через **сервисный аккаунт** `terraform-sa` (роль `editor`) и его авторизованный ключ `key.json`. Ключ лежит рядом с проектом и **добавлен в `.gitignore`** (в git не попадает). Путь к ключу вынесен в переменную `service_account_key_file`.
- Секреты (`cloud_id`, `folder_id`, публичный ssh-ключ) заданы в `personal.auto.tfvars` — этот файл в `.gitignore`.

---

## Задание 1

Изучил проект, настроил провайдера, создал сервисный аккаунт с ключом, записал публичный ssh-ключ в переменную `vms_ssh_root_key`, исправил намеренные ошибки и поднял первую ВМ.

### Версия Terraform

![terraform version](img/01-task1-tf-version.png)

### Намеренные ошибки (пункт 1.4)

В `main.tf` в ресурсе `yandex_compute_instance` было задано `platform_id = "standart-v4"`. Здесь сразу несколько проблем:

1. **Опечатка в слове:** `standart` вместо `standard`.
2. **Несуществующая версия платформы:** в линейке `standard` Yandex Cloud есть платформы `standard-v1`, `standard-v2`, `standard-v3`, но **нет** `standard-v4`. При `apply` облако отвечает: `Platform "standard-v4" not found`.

Важный момент: эту ошибку **`terraform validate` не ловит** — синтаксически строка корректна, проблема проявляется только при обращении к API во время `apply`. То есть `validate` проверяет синтаксис конфигурации, но не существование ресурсов в облаке.

Кроме того, исходные параметры ресурсов (`cores = 1`, `core_fraction = 5`) на доступной актуальной платформе не проходят:
- на `standard-v3` допустимы `core_fraction` ∈ {20, 50, 100} (ошибка `core fraction is not available`);
- на `standard-v1` минимальное число ядер — 2 (ошибка `number of cores is not available`).

**Исправил** на рабочую комбинацию: платформа `standard-v3`, `cores = 2`, `core_fraction = 20`, `memory = 1`. При этом `preemptible = true` оставил, так что ВМ остаётся бюджетной.

![Ошибка платформы при apply](img/02b-task1-platform-error.png)

### План и применение

После исправления `terraform plan` отработал чисто, а `terraform apply` создал сеть, подсеть и ВМ:

![terraform plan](img/02-task1-plan.png)

![terraform apply complete](img/03-task1-apply.png)

### Проверка ВМ (пункты 1 и 5)

ВМ `netology-develop-platform-web` в консоли Yandex Cloud, виден публичный IPv4 `93.77.180.81`:

![ВМ в консоли Yandex Cloud](img/04-task1-vm-console.png)

Подключился к ВМ по ssh под пользователем `ubuntu` (предварительно добавив ключ в ssh-агент `eval $(ssh-agent) && ssh-add`) и выполнил `curl ifconfig.me`. Внешний IP совпал с тем, что в консоли — `93.77.180.81`:

![ssh + curl ifconfig.me](img/05-task1-curl.png)

### Ответ на пункт 6 — `preemptible = true` и `core_fraction = 5`

- **`preemptible = true`** — «прерываемая» ВМ. Облако может остановить её в любой момент, и она живёт максимум 24 часа, зато стоит существенно дешевле обычной. В обучении это идеально: учебные ВМ нужны ненадолго, кратковременные простои некритичны, а экономия гранта большая.
- **`core_fraction = 5`** — гарантированная доля производительности vCPU (5%). Ядро формально есть, но базово гарантируется лишь 5% его мощности (остальное — по возможности). Для учебных задач, где ВМ почти простаивает, этого достаточно, а платишь намного меньше, чем за полноценное ядро (`core_fraction = 100`).

Вместе они дают самую дешёвую конфигурацию — то, что нужно для учёбы, чтобы грант не таял. (На платформе `standard-v3` минимально допустимая доля — 20%, поэтому в рабочем коде указано `core_fraction = 20`.)

---

## Задание 2

Заменил все хардкод-значения ресурсов `yandex_compute_image` и `yandex_compute_instance` на отдельные переменные с префиксом `vm_web_` (`vm_web_name`, `vm_web_platform_id`, `vm_web_cores`, `vm_web_memory`, `vm_web_core_fraction`, `vm_web_image_family`). Объявил их в файле переменных с обязательным указанием типа и `default`, равным прежним значениям.

После рефакторинга `terraform plan` показал отсутствие изменений — значит значения не поменялись, только источник стал переменным:

![plan — No changes](img/06-task2-plan-nochanges.png)

---

## Задание 3

Создал файл `vms_platform.tf`, перенёс в него переменные первой ВМ (`vm_web_*`), затем объявил переменные второй ВМ с префиксом `vm_db_` в том же файле. Скопировал блок ресурса ВМ и создал вторую ВМ `netology-develop-platform-db` с `cores = 2, memory = 2, core_fraction = 20` в зоне `ru-central1-b`.

Поскольку существующая подсеть `develop` находится в зоне `ru-central1-a`, а ВМ можно создать только там, где есть подсеть, я добавил отдельную подсеть `develop-b` в зоне `ru-central1-b` (CIDR `10.0.2.0/24`) и подключил к ней `db`.

`terraform apply` создал подсеть и вторую ВМ:

![plan — 2 to add](img/07-task3-plan.png)

![apply complete](img/08-task3-apply.png)

---

## Задание 4

В `outputs.tf` объявил **один** output `vms_info`, содержащий `instance_name`, `external_ip` и `fqdn` для каждой ВМ (без хардкода — всё из ресурсов):

```hcl
output "vms_info" {
  description = "instance_name, external_ip и fqdn для каждой ВМ"
  value = {
    web = {
      instance_name = yandex_compute_instance.platform.name
      external_ip   = yandex_compute_instance.platform.network_interface[0].nat_ip_address
      fqdn          = yandex_compute_instance.platform.fqdn
    }
    db = {
      instance_name = yandex_compute_instance.platform_db.name
      external_ip   = yandex_compute_instance.platform_db.network_interface[0].nat_ip_address
      fqdn          = yandex_compute_instance.platform_db.fqdn
    }
  }
}
```

Вывод `terraform output`:

```
vms_info = {
  "db" = {
    "external_ip" = "46.243.211.28"
    "fqdn" = "epdktdo2c2llspfe678q.auto.internal"
    "instance_name" = "netology-develop-platform-db"
  }
  "web" = {
    "external_ip" = "93.77.180.81"
    "fqdn" = "fhmufcphk62k0c3s93ne.auto.internal"
    "instance_name" = "netology-develop-platform-web"
  }
}
```

![terraform output](img/09-task4-output.png)

---

## Задание 5

В файле `locals.tf` в одном local-блоке описал имя каждой ВМ, собрав его интерполяцией `${...}` из **нескольких** переменных:

```hcl
locals {
  vm_web_name = "${var.vm_name_prefix}-${var.vm_name_env}-platform-${var.vm_web_role}"
  vm_db_name  = "${var.vm_name_prefix}-${var.vm_name_env}-platform-${var.vm_db_role}"
}
```

Затем заменил `name` внутри ресурсов ВМ на `local.vm_web_name` и `local.vm_db_name`. Так как собранные имена совпадают с прежними, `terraform plan` показал отсутствие изменений:

![plan — No changes](img/10-task5-plan-nochanges.png)

---

## Задание 6

1. Вместо трёх переменных `*_cores`, `*_memory`, `*_core_fraction` объединил конфигурации обеих ВМ в **одну** map-переменную `vms_resources` (вложенный `map(object)`):

```hcl
variable "vms_resources" {
  type = map(object({
    cores         = number
    memory        = number
    core_fraction = number
  }))
  default = {
    web = { cores = 2, memory = 1, core_fraction = 20 }
    db  = { cores = 2, memory = 2, core_fraction = 20 }
  }
}
```

В ресурсах ВМ значения берутся как `var.vms_resources["web"].cores` и т.д.

2. Сделал общий для всех ВМ блок `metadata`: объявил отдельную map-переменную `metadata` и собираю значение в `locals.tf` (чтобы подставить ssh-ключ через интерполяцию):

```hcl
locals {
  metadata = {
    serial-port-enable = 1
    ssh-keys           = "ubuntu:${var.vms_ssh_root_key}"
  }
}
```

В обоих ресурсах ВМ: `metadata = local.metadata`.

3. Закомментировал все переменные, которые после рефакторинга больше не используются: `vm_web_name`, `vm_db_name`, `vm_web_cores`, `vm_web_memory`, `vm_web_core_fraction`, `vm_db_cores`, `vm_db_memory`, `vm_db_core_fraction`.

4. `terraform plan` — изменений нет (значения в map совпадают с прежними):

![plan — No changes](img/11-task6-plan-nochanges.png)

---

## Удаление ресурсов

После сдачи все созданные ресурсы удалены командой `terraform destroy`, чтобы не расходовать грант.

## Итог

Выполнены все обязательные задания (1–6): создание ресурсов в Yandex Cloud через Terraform, авторизация через сервисный аккаунт, вынос хардкода в переменные с префиксами, вторая ВМ в отдельном файле и зоне, единый output, сборка имён через locals с интерполяцией нескольких переменных, объединение конфигов ВМ в map-переменную и общий блок metadata.