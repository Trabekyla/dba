# Инструменты моделирования данных: от dbdiagram.io (DBML) и PlantUML до Reverse Engineering из PostgreSQL

## 1. Цель и актуальность

При проектировании и сопровождении баз данных схема быстро устаревает: разработчики накатывают SQL-миграции, а документация и ручные диаграммы отстают от реальной структуры production-БД.

**Цель работы** — рассмотреть современные подходы к моделированию данных («Schema-as-Code» и визуальный реверс-инжиниринг) и на практике продемонстрировать автоматическую генерацию интерактивной ER-диаграммы и документации из живой базы данных PostgreSQL.

**Решаемые проблемы:**
* Синхронизация документации со схемой БД в CI/CD без ручного перерисовывания диаграмм.
* Быстрое погружение новых разработчиков и DBA в незнакомую базу данных.
* Автоматический поиск архитектурных аномалий (таблицы без первичных ключей, «висячие» таблицы без связей, отсутствие индексов на внешних ключах).

---

## 2. Архитектура

Пайплайн автоматического реверс-инжиниринга схемы базы данных в изолированном Docker-окружении:

```mermaid
flowchart LR
    SQL[sql/demo.sql\nDDL + комментарии] -->|Инициализация| PG[(PostgreSQL 17\nport 5433)]
    PG -->|Чтение метаданных\npg_catalog / information_schema| SPY[SchemaSpy + Graphviz\nDocker контейнер]
    SPY -->|Генерация| HTML[HTML-документация\nи SVG/PNG ER-диаграммы]
```

**Особенности моделирования в примере (система бронирования):**
Вместо хранения списка участников мероприятия в виде массива (`INT[]`), что нарушает первую нормальную форму и делает связи невидимыми для инструментов реверс-инжиниринга, использована промежуточная таблица `event_registrations` (связь «многие-ко-многим») с явными внешними ключами (`FOREIGN KEY`).

---

## 3. Установка и развёртывание

### Предварительные требования
* Установленный **Docker Desktop** (Windows/macOS) или **Docker Engine + Docker Compose** (Linux).

### Конфигурация стенда (`docker-compose.yml`)

```yaml
services:
  postgres:
    image: postgres:17-alpine
    container_name: booking_db
    environment:
      POSTGRES_DB: booking
      POSTGRES_USER: dba_user
      POSTGRES_PASSWORD: dba_password
    ports:
      - "5433:5432"
    volumes:
      - ./sql/demo.sql:/docker-entrypoint-initdb.d/demo.sql
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U dba_user -d booking"]
      interval: 5s
      timeout: 5s
      retries: 5

  schemaspy:
    image: schemaspy/schemaspy:latest
    container_name: booking_erd_gen
    depends_on:
      postgres:
        condition: service_healthy
    volumes:
      - ./output:/output
    command:
      - "-t"
      - "pgsql11"
      - "-host"
      - "postgres"
      - "-port"
      - "5432"
      - "-db"
      - "booking"
      - "-u"
      - "dba_user"
      - "-p"
      - "dba_password"
      - "-s"
      - "public"
```

### Запуск стенда

```bash
# 1. Запуск PostgreSQL и генерация ER-диаграмм через SchemaSpy
docker compose up

# 2. Открытие сгенерированного отчёта в браузере (Windows)
start output/index.html
```

---

## 4. Демонстрация

### Фрагмент инициализирующего скрипта (`sql/demo.sql`)

```sql
CREATE TABLE events (
    id SERIAL PRIMARY KEY,
    title VARCHAR(250) NOT NULL,
    venue_id INT NOT NULL REFERENCES venues(id) ON DELETE RESTRICT,
    organizer_id INT NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    start_time TIMESTAMP NOT NULL,
    end_time TIMESTAMP NOT NULL,
    CONSTRAINT check_event_dates CHECK (end_time > start_time)
);
COMMENT ON TABLE events IS 'Мероприятия, привязанные к площадке и времени';
```

### Проверка метаданных в работающем контейнере PostgreSQL

```bash
docker exec -it booking_db psql -U dba_user -d booking -c "\dt"
```

**Вывод терминала:**

```text
                List of relations
 Schema |        Name         | Type  |  Owner   
--------+---------------------+-------+----------
 public | event_registrations | table | dba_user
 public | events              | table | dba_user
 public | users               | table | dba_user
 public | venues              | table | dba_user
(4 rows)
```

### Результат генерации SchemaSpy

После выполнения `docker compose up` в директории `output/` формируется статический веб-портал с интерактивной схемой связей (`screenshots/erd-relationships.png`):

![ER-диаграмма SchemaSpy](screenshots/erd-relationships.png)

---

## 5. PlantUML-диаграмма

ER-диаграмма предметной области в нотации «воронья лапка» (Crow's Foot), описывающая схему в формате «Diagram-as-Code» (`diagrams/arch.puml`):

```plantuml
@startuml
hide circle
skinparam linetype ortho

entity "users" as users {
  * **id** : serial <<PK>>
  --
  * full_name : varchar(150)
  * email : varchar(100) <<UQ>>
    created_at : timestamp
}

entity "venues" as venues {
  * **id** : serial <<PK>>
  --
  * name : varchar(200)
  * address : text
  * capacity : int
}

entity "events" as events {
  * **id** : serial <<PK>>
  --
  * title : varchar(250)
  * venue_id : int <<FK>>
  * organizer_id : int <<FK>>
  * start_time : timestamp
  * end_time : timestamp
}

entity "event_registrations" as reg {
  * **event_id** : int <<PK, FK>>
  * **user_id** : int <<PK, FK>>
  --
    registered_at : timestamp
    status : varchar(20)
}

venues ||--o{ events : "проводится в"
users ||--o{ events : "организует"
events ||--o{ reg : "включает"
users ||--o{ reg : "записывается"
@enduml
```

---

## 6. Сравнение с альтернативами

| Критерий | SchemaSpy (CLI / Docker) | dbdiagram.io (DBML) | DBeaver (GUI) | PlantUML / Mermaid |
| :--- | :--- | :--- | :--- | :--- |
| **Основной сценарий** | Автогенерация документации и ERD из живой БД | Быстрое проектирование «с нуля» (Schema-first) | Администрирование БД и ручной просмотр ERD | Документация в Git (Docs-as-Code) |
| **Reverse Engineering из БД** | Да (полный + поиск аномалий) | Частично (через импорт SQL-дампа или CLI) | Да (интерактивно в интерфейсе) | Нет (только через сторонние утилиты вроде `tbls`) |
| **Автоматизация в CI/CD** | Отличная (запуск в Docker одной командой) | Средняя (через `@dbml/cli`) | Нет (требует GUI) | Отличная (нативный рендеринг в GitHub/GitLab/GitVerse) |
| **Поддержка комментариев БД** | Подтягивает `COMMENT ON` автоматически | Через `Note:` в DBML | Отображает в свойствах таблицы | Вручную в коде диаграммы |
| **Лицензия и стоимость** | Open Source (LGPL) | Freemium (ограничения в бесплатной версии) | Community Edition (Apache 2.0) / PRO | Open Source |

---

## 7. Ограничения и когда НЕ применять

* **Схемы с тысячами таблиц (монолитные ERP):** Глобальная ER-диаграмма на 500+ таблиц превращается в нечитаемую «паутину». В таких случаях схему нужно разбивать на логические домены/схемы (`SCHEMA`) или использовать DBeaver с ручной выборкой подмножества таблиц.
* **БД без декларативных внешних ключей (FOREIGN KEY):** Если целостность связей поддерживается только на уровне кода приложения (частая практика в высоконагруженных системах или при шардировании), SchemaSpy и DBeaver не смогут автоматически построить линии связей между таблицами.
* **Проектирование новой системы (Greenfield):** Когда базы данных ещё не существует, начинать удобнее с DBML (`dbdiagram.io`) или PlantUML, а не поднимать БД ради генерации схемы.
* **Безопасность production:** Запускать инструменты реверс-инжиниринга напрямую против боевой БД нежелательно из-за нагрузки на системные каталоги (`pg_catalog`); лучше использовать read-replica или тестовый стенд из миграций.

---

## 8. Ссылки

1. [Официальная документация SchemaSpy](https://readthedocs.io)
2. [Спецификация языка разметки DBML (Database Markup Language)](https://dbdiagram.io)
3. [Документация PlantUML: Entity Relationship Diagrams](https://plantuml.com)
4. [Документация Mermaid: Entity Relationship Diagrams](https://js.org)
5. [Документация PostgreSQL: System Catalogs (`pg_catalog`)](https://postgresql.org)
