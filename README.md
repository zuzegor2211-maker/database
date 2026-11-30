# Групповой проект по дисциплине «Базы данных»

> **Краткое описание:** Сквозной проект по проектированию, реализации, защите и оптимизации базы данных PostgreSQL на реальном датасете объёмом от 1 000 000 строк.

## Команда и распределение ролей

| Роль | Участник (ФИО / GitHub) | Зона ответственности | ТЗ |
| :--- | :--- | :--- | :--- |
| **Аналитик** | `[Чубаров Кирилл Олегович / @Owl170]` | Выбор датасета (1M+ строк), анализ предметной области, ER-диаграмма, `schema.sql`, `data_map.md`, `access_matrix.md`, `queries.sql` (6–8 запросов + VIEW + MATERIALIZED VIEW) | [TZ_ANALYST.md](docs/planning/TZ_ANALYST.md) |
| **Администратор** | `[Антонов / @username]` | Функции/процедуры PL/pgSQL, триггеры бизнес-логики и аудита (`triggers_functions.sql`), роли и права DCL (`roles.sql`), сбор статистики PostgreSQL | [TZ_ADMIN.md](docs/planning/TZ_ADMIN.md) |
| **Разработчик** | `[Зузов Егор Анатольевич / @username]` | Загрузка данных (`seed.sql` / batch-скрипт), `python/db_access.py` (psycopg/SQLAlchemy, транзакции, pandas, DQ, паттерн СУБД), оптимизация и `EXPLAIN ANALYZE` | [TZ_DEVELOPER.md](docs/planning/TZ_DEVELOPER.md) |

## Датасет проекта

Для проекта выбрал **Home Credit Default Risk**. В датасете есть заявки на кредиты, данные из кредитного бюро и история платежей.

Проверил через pandas **58 489 893 строки** в восьми таблицах. В датасете 13 файлов Parquet общим размером около 1,2 ГБ. В самой большой таблице `bureau_balance` 27 299 925 строк, пропусков в ней нет.

[Описание на Kaggle](https://www.kaggle.com/competitions/home-credit-default-risk/data) · [Файлы на Hugging Face](https://huggingface.co/datasets/mohameddhameem/home-credit-default-risk/tree/0c3a5ef31b39190ca2ac649d79b42c7f5b078227)

Чтобы скачать данные в папку рядом с репозиторием, запусти из корня проекта эти команды:

```bash
python -m pip install huggingface_hub
hf download mohameddhameem/home-credit-default-risk --repo-type dataset --revision 0c3a5ef31b39190ca2ac649d79b42c7f5b078227 --include "*/*.parquet" --exclude "sample_submission/*" --local-dir "../datasets/home-credit"
```

## Планирование и рабочие инструкции

- [План работы на 16 дней (30.11 — 16.12.2026)](docs/planning/PROJECT_PLAN_16_DAYS.md)
- [Правила работы с Git и GitHub](docs/planning/GIT_WORKFLOW.md)
- [Подготовка к перекрёстной защите](docs/planning/DEFENSE_PREP.md)

## Структура репозитория

```text
/
├── docs/
│   ├── analysis/
│   │   ├── data_map.md          # Описание предметной области и карта данных
│   │   ├── access_matrix.md     # Матрица доступа и требования к защите (152-ФЗ)
│   │   └── data_flow.png        # Схема потоков данных
│   ├── diagrams/
│   │   └── er_diagram.png       # ER-диаграмма (минимум 8 сущностей)
│   └── planning/                # План на 16 дней, ТЗ по ролям, Git-инструкция, подготовка к защите
├── sql/
│   ├── schema.sql               # DDL-скрипт (таблицы, PK/FK/CHECK/UNIQUE/NOT NULL, индексы)
│   ├── seed.sql                 # Тестовые данные (или ссылка/инструкция к Python-генератору)
│   ├── queries.sql              # 6–8 аналитических запросов, VIEW, MATERIALIZED VIEW
│   ├── triggers_functions.sql   # PL/pgSQL функции, триггеры, audit_log, статистика
│   └── roles.sql                # DCL-скрипты (роли, GRANT/REVOKE)
├── python/
│   ├── db_access.py             # Подключение, параметризованный SELECT, транзакции, pandas, batch, DQ, паттерн
│   └── requirements.txt         # Зависимости Python
├── .env.example                 # Шаблон переменных окружения
├── .gitignore                   # Исключения для Git
├── README.md                    # Описание проекта и результаты EXPLAIN ANALYZE
└── report.pdf                   # Пояснительная записка (собирается из report_template.md)
```

## Быстрый старт (воспроизведение проекта)

1. Клонируйте репозиторий и создайте файл `.env` на основе `.env.example`.
2. Создайте базу данных в PostgreSQL 16+:
   ```bash
   createdb -U postgres course_project_db
   ```
3. Последовательно выполните SQL-скрипты:
   ```bash
   psql -U postgres -d course_project_db -f sql/schema.sql
   psql -U postgres -d course_project_db -f sql/triggers_functions.sql
   psql -U postgres -d course_project_db -f sql/roles.sql
   psql -U postgres -d course_project_db -f sql/seed.sql
   psql -U postgres -d course_project_db -f sql/queries.sql
   ```
4. Установите зависимости и запустите Python-скрипт:
   ```bash
   python3 -m venv .venv
   source .venv/bin/activate  # Windows: .venv\Scripts\activate
   pip install -r python/requirements.txt
   python python/db_access.py
   ```

## Результаты оптимизации и EXPLAIN ANALYZE

> Заполняется **Разработчиком** на Этапе 7 (Дни 10–12). Перед замером «До» обязательно сбрасывать кеш / перезапускать PostgreSQL, чтобы получить честную холодную статистику.

| № | Запрос (краткое описание) | Созданный индекс / оптимизация | Время до (ms) | Время после (ms) | Тип сканирования до / после | Buffers (shared read/hit) до / после |
| :- | :--- | :--- | :---: | :---: | :--- | :--- |
| 1 | ТОП-5 заёмщиков по чистой прибыли | `[например, idx_... (B-tree)]` | `—` | `—` | `Seq Scan -> Index Scan` | `—` |
| 2 | Кредиты с обеспечением < 80% | `[индекс]` | `—` | `—` | `—` | `—` |
| 3 | Аналитический JOIN + GROUP BY | `[индекс]` | `—` | `—` | `—` | `—` |
| 4 | Запрос 4 | `[индекс]` | `—` | `—` | `—` | `—` |
| 5 | Запрос 5 (+ доп. оптимизация: партицирование / переписывание) | `[индекс / оптимизация]` | `—` | `—` | `—` | `—` |

### Разбор статистики выполнения

*(Разработчик добавляет сюда подробный разбор планов `EXPLAIN (ANALYZE, BUFFERS)` до и после оптимизации для каждого из 5 запросов.)*
