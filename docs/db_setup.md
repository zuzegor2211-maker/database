# Настройка окружения PostgreSQL для команды

- **Версия СУБД:** PostgreSQL 16 (portable ZIP-binaries для Windows)
- **Имя базы данных:** `course_project_db`
- **Хост / порт:** `localhost:5432`
- **Включённые расширения:** `pg_stat_statements`

## Как развернуть БД локально

Мы используем портативную версию PostgreSQL 16 для Windows (скачан ZIP-архив с официального сайта). 

1. Распаковать архив в удобную папку.
2. Открыть командную строку в папке `bin` (где лежат `psql.exe` и `pg_ctl.exe`).
3. Инициализировать базу (если папки `C:\pgdata` еще нет):
   ```cmd
   initdb -D "C:\pgdata" -U postgres -E UTF8