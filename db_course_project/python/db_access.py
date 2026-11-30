"""
Модуль программного доступа к PostgreSQL (Этап 6).
Ответственный: Разработчик.

Требуемый функционал по методичке:
1. Подключение к PostgreSQL через psycopg / SQLAlchemy (параметры из .env).
2. Параметризованный SELECT-запрос по идентификатору заёмщика.
3. INSERT или UPDATE внутри транзакции с обработкой ошибок и rollback.
4. Выгрузка данных из MATERIALIZED VIEW в pandas.DataFrame и сохранение в CSV.
5. Batch-загрузка данных (1M+ строк) в набор таблиц.
6. Проверка качества данных (количество строк, пропуски, дубли по ключам).
7. Реализация одного из паттернов работы с СУБД
   (переливка и версионирование ИЛИ разделение нагрузки / репликация).
"""

import os
from pathlib import Path
from typing import Any, Iterable

import pandas as pd
import psycopg
from dotenv import load_dotenv

load_dotenv()


def get_connection() -> psycopg.Connection:
    """Создаёт подключение к PostgreSQL на основе переменных окружения."""
    return psycopg.connect(
        host=os.getenv("DB_HOST", "localhost"),
        port=int(os.getenv("DB_PORT", "5432")),
        dbname=os.getenv("DB_NAME", "course_project_db"),
        user=os.getenv("DB_USER", "postgres"),
        password=os.getenv("DB_PASSWORD", ""),
    )


def get_borrower_by_id(conn: psycopg.Connection, borrower_id: int) -> list[tuple[Any, ...]]:
    """Пункт 2: Параметризованный SELECT-запрос по идентификатору заёмщика."""
    query = "SELECT * FROM borrowers WHERE borrower_id = %s;"
    with conn.cursor() as cur:
        cur.execute(query, (borrower_id,))
        return cur.fetchall()


def insert_loan_with_transaction(
    conn: psycopg.Connection,
    borrower_id: int,
    loan_type_id: int,
    principal_amount: float,
    interest_rate: float,
) -> None:
    """Пункт 3: INSERT/UPDATE в транзакции с обработкой ошибок и откатом (ROLLBACK)."""
    try:
        with conn.transaction():
            with conn.cursor() as cur:
                cur.execute(
                    """
                    INSERT INTO loans (borrower_id, loan_type_id, principal_amount, interest_rate, issue_date, status)
                    VALUES (%s, %s, %s, %s, CURRENT_DATE, 'PENDING');
                    """,
                    (borrower_id, loan_type_id, principal_amount, interest_rate),
                )
        print("Транзакция успешно зафиксирована (COMMIT).")
    except psycopg.Error as exc:
        # При использовании контекстного менеджера conn.transaction() откат выполняется автоматически.
        print(f"Ошибка БД — выполнен откат (ROLLBACK): {exc}")


def export_mv_to_csv(conn: psycopg.Connection, mv_name: str, output_path: Path) -> pd.DataFrame:
    """Пункт 4: Выгрузка MATERIALIZED VIEW в pandas DataFrame и сохранение в CSV."""
    query = f"SELECT * FROM {mv_name};"
    df = pd.read_sql_query(query, conn)
    output_path.parent.mkdir(parents=True, exist_ok=True)
    df.to_csv(output_path, index=False)
    print(f"Выгружено {len(df)} строк в {output_path}")
    return df


def batch_load_rows(
    conn: psycopg.Connection,
    table_name: str,
    columns: list[str],
    rows: Iterable[tuple[Any, ...]],
) -> None:
    """Пункт 5: Быстрая batch-загрузка данных через COPY."""
    col_list = ", ".join(columns)
    copy_sql = f"COPY {table_name} ({col_list}) FROM STDIN"
    with conn.cursor() as cur:
        with cur.copy(copy_sql) as copy:
            for row in rows:
                copy.write_row(row)
    conn.commit()


def run_data_quality_checks(conn: psycopg.Connection, table_name: str, key_column: str) -> dict[str, Any]:
    """Пункт 6: Проверка качества данных (количество строк, пропуски, дубли по ключу)."""
    # TODO: расширить проверку пропусков по всем колонкам таблицы
    with conn.cursor() as cur:
        cur.execute(f"SELECT COUNT(*) FROM {table_name};")
        total_rows = cur.fetchone()[0]

        cur.execute(
            f"SELECT COUNT(*) FROM {table_name} WHERE {key_column} IS NULL;"
        )
        null_keys = cur.fetchone()[0]

        cur.execute(
            f"""
            SELECT COUNT(*) FROM (
                SELECT {key_column}
                FROM {table_name}
                GROUP BY {key_column}
                HAVING COUNT(*) > 1
            ) dup;
            """
        )
        duplicate_keys = cur.fetchone()[0]

    report = {
        "table": table_name,
        "total_rows": total_rows,
        "null_keys": null_keys,
        "duplicate_keys": duplicate_keys,
    }
    print("DQ Report:", report)
    return report


def run_db_pattern_demo(conn: psycopg.Connection) -> None:
    """
    Пункт 7: Реализация выбранного паттерна работы с СУБД:
    - Вариант A: Переливка через staging-таблицу и версионирование (SCD Type 2 / UPSERT).
    - Вариант B: Разделение нагрузки (Write → Primary, Read → Replica).
    """
    # TODO: реализовать выбранный паттерн и описать его в README.md и report.pdf
    raise NotImplementedError("Реализуйте выбранный паттерн работы с СУБД (Этап 6, п. 6).")


if __name__ == "__main__":
    print("Каркас db_access.py готов. Настройте .env и раскомментируйте вызовы после наполнения БД.")
