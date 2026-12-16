# Групповой проект по дисциплине «Базы данных»

> **Краткое описание:** Сквозной проект по проектированию, реализации, защите и оптимизации базы данных PostgreSQL на реальном датасете объёмом от 1 000 000 строк.

## Команда и распределение ролей

| Роль | Участник (ФИО / GitHub) | Зона ответственности | ТЗ |
| :--- | :--- | :--- | :--- |
| **Аналитик** | `[Чубаров Кирилл Олегович / @Owl170]` | Выбор датасета (1M+ строк), анализ предметной области, ER-диаграмма, `schema.sql`, `data_map.md`, `access_matrix.md`, `queries.sql` (6–8 запросов + VIEW + MATERIALIZED VIEW) | [TZ_ANALYST.md](docs/planning/TZ_ANALYST.md) |
| **Администратор** | `[Антонов / @dananton228-gif]` | Функции/процедуры PL/pgSQL, триггеры бизнес-логики и аудита (`triggers_functions.sql`), роли и права DCL (`roles.sql`), сбор статистики PostgreSQL | [TZ_ADMIN.md](docs/planning/TZ_ADMIN.md) |
| **Разработчик** | `[Зузов Егор Анатольевич / @zuzegor2211-maker]` | Загрузка данных (`seed.sql` / batch-скрипт), `python/db_access.py` (psycopg/SQLAlchemy, транзакции, pandas, DQ, паттерн СУБД), оптимизация и `EXPLAIN ANALYZE` | [TZ_DEVELOPER.md](docs/planning/TZ_DEVELOPER.md) |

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

Замеры выполнены на PostgreSQL 16.16 в Docker (`shared_buffers = 256 МБ`, `work_mem = 32 МБ`) на **7 175 721 строке** в 16 таблицах ([лог импорта](docs/evidence/load.txt)). До замеров оставили `PK`, `UNIQUE` и базовый индекс `idx_loans_borrower_id`, затем выполнили `VACUUM ANALYZE`, добавили 3 индекса из блока `BENCHMARK_INDEXES` в [`sql/schema.sql`](sql/schema.sql) и повторили `ANALYZE`. Перед каждым из 11 запусков контейнер перезапускался (`docker restart`) для очистки общих буферов PostgreSQL.

| № | Запрос (краткое описание) | Созданный индекс / оптимизация | Время до (ms) | Время после (ms) | Основные операции до / после | Buffers (`shared read/hit`) до → после |
| :- | :--- | :--- | :---: | :---: | :--- | :--- |
| 1 | ТОП-5 заёмщиков по чистой прибыли | `ix_profit_year` (`B-tree`) | `68.045` | `0.727` | `Seq Scan` → `Index Only Scan` | `3359/3423` → `33/15` |
| 2 | Кредиты с обеспечением < 80% | Контрольный запрос (без нового индекса) | `526.504` | `543.280` | `Seq Scan + Hash Join` в обоих | `13899/4836` → `13899/4836` |
| 4 | ТОП-3 по долгу по типу дохода (`DENSE_RANK`) | `ix_active_debt` (частичный + `INCLUDE`) | `1235.347` | `854.031` | `Seq Scan + Hash Join` → `Index Only Scan + Merge Join` | `15730/9` → `6392/6` |
| 5 | Помесячная динамика выдач (`LAG`) | `ix_issuance` (покрывающий + `INCLUDE`) | `100.526` | `76.716` | `Seq Scan` → `Index Only Scan` | `22902/96` → `1773/6` |
| 7 | Просрочка по продуктам бюро | Переписывание: группировка до `JOIN` | `169.247` | `165.442` | `Seq Scan + Hash Join` в обоих | `18334/33` → `18334/33` |

Сравниваются `Execution Time` и буферы корня плана. В [`docs/benchmarks/summary.json`](docs/benchmarks/summary.json) сохранены все метрики, время старта сервера и `SHA-256` результата `COPY` (для всех пар «до / после» хеши совпали). Полные JSON-планы находятся в `docs/benchmarks/`.

### Разбор статистики выполнения

1. **Запрос 1 (ТОП-5 по прибыли):** условие равенства по году позволяет начать с нужного участка B-tree `ix_profit_year`, далее строки уже отсортированы по убыванию `net_profit` и `borrower_id`. Из индекса читаются первые 5 записей, число прочитанных блоков упало с `3359` до `33`, время — в **93,6 раза** (`68.045` → `0.727` мс).
2. **Запрос 2 (залоги < 80%):** для всех 82 636 совпадений нужно собрать суммы по договорам и прочитать обе таблицы целиком. Планировщик выбрал `Seq Scan + Hash Join`, число буферов не изменилось, отдельный индекс в пробном прогоне не использовался.
3. **Запрос 4 (ранжирование по долгу):** частичный индекс `ix_active_debt` (`WHERE status = 'ACTIVE'`) с `INCLUDE (outstanding_principal)` даёт упорядоченный поток активных договоров по заёмщику (`Index Only Scan`) и `Merge Join`. Прочитанных блоков стало меньше в 2,46 раза (`15730` → `6392`), время сократилось на **30,9%**.
4. **Запрос 5 (динамика выдач):** покрывающий индекс `ix_issuance` (`issue_date DESC INCLUDE (principal_amount)`) позволяет считать объёмы за 25 месяцев через `Index Only Scan`. Чтение блоков снизилось с `22902` до `1773`, время — на **23,7%**.
5. **Запрос 7 и дополнительная оптимизация (переписывание запроса):** на одной и той же схеме с индексами [исходный вариант Запроса 7](tools/q7_original.sql) соединял каждую из 1,7 млн записей `bureau_loans` со справочником `loan_types` до агрегации и выполнялся `260.283` мс. После переписывания (сначала `GROUP BY loan_type_id, currency_code HAVING COUNT(*) >= 100`, затем `JOIN loan_types`) время снизилось до `165.442` мс — ускорение на **36,4%** ([исходный план](docs/benchmarks/original_q7.json), [итоговый план](docs/benchmarks/after_q7.json)).
