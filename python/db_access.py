"""
Модуль программного доступа к PostgreSQL (Этап 6 — Разработчик).

Реализованные требования методички:
1. Подключение к PostgreSQL через psycopg 3 с параметрами из .env.
2. Параметризованный SELECT-запрос по borrower_id (защита от SQL-инъекций).
3. INSERT/UPDATE внутри транзакции с обработкой ошибок и ROLLBACK (включая
   демонстрацию отката при нарушении ограничения / триггера лимита 50%).
4. Выгрузка витрины MATERIALIZED VIEW (mv_borrower_risk_mart) в pandas.DataFrame
   и сохранение результата в локальный CSV-файл (exports/, вне Git).
5. Быстрая batch-загрузка данных в таблицы через COPY ... FROM STDIN (FORMAT csv).
6. Проверка качества данных (Data Quality): количество строк, пропуски (NULL)
   и дубли по ключевым полям.
7. Паттерн работы с СУБД («переливка и версионирование / UPSERT через staging»):
   загрузка входящего батча во временную staging-таблицу + атомарная переливка
   в financial_reports через INSERT ... ON CONFLICT (borrower_id, report_year) DO UPDATE.

Запуск:
    python python/db_access.py
"""

import io
import os
from pathlib import Path
from typing import Any

import pandas as pd
import psycopg
from dotenv import load_dotenv
from sqlalchemy import create_engine

load_dotenv()


# =============================================================================
# 1. Подключение к PostgreSQL через psycopg 3 и SQLAlchemy (из .env)
# =============================================================================

def get_connection() -> psycopg.Connection:
    return psycopg.connect(
        host=os.getenv("DB_HOST", "127.0.0.1"),
        port=int(os.getenv("DB_PORT", "5434")),
        dbname=os.getenv("DB_NAME", "project_db"),
        user=os.getenv("DB_USER", "student"),
        password=os.getenv("DB_PASSWORD", ""),
    )


def get_sqlalchemy_engine():
    host = os.getenv("DB_HOST", "127.0.0.1")
    port = os.getenv("DB_PORT", "5434")
    dbname = os.getenv("DB_NAME", "project_db")
    user = os.getenv("DB_USER", "student")
    password = os.getenv("DB_PASSWORD", "")
    return create_engine(f"postgresql+psycopg://{user}:{password}@{host}:{port}/{dbname}")


# =============================================================================
# 2. Параметризованный SELECT-запрос по идентификатору заёмщика
# =============================================================================

def get_borrower_profile(conn: psycopg.Connection, borrower_id: int) -> dict[str, Any] | None:
    """Безопасный параметризованный SELECT (%s) без конкатенации строк."""
    query = """
        SELECT
            b.borrower_id,
            b.full_name,
            la.income_type,
            la.declared_income,
            fr.report_year,
            fr.revenue,
            fr.net_profit,
            COUNT(l.loan_id) AS loans_count,
            COALESCE(SUM(l.outstanding_principal) FILTER (WHERE l.status = 'ACTIVE'), 0) AS active_debt
        FROM borrowers b
        LEFT JOIN loan_applications la ON la.borrower_id = b.borrower_id
        LEFT JOIN financial_reports fr ON fr.borrower_id = b.borrower_id
        LEFT JOIN loans l              ON l.borrower_id = b.borrower_id
        WHERE b.borrower_id = %s
        GROUP BY b.borrower_id, b.full_name, la.income_type, la.declared_income,
                 fr.report_year, fr.revenue, fr.net_profit
        ORDER BY fr.report_year DESC NULLS LAST
        LIMIT 1;
    """
    with conn.cursor() as cur:
        cur.execute(query, (borrower_id,))
        row = cur.fetchone()
        if not row:
            return None
        cols = [desc.name for desc in cur.description]
        return dict(zip(cols, row))


# =============================================================================
# 3. INSERT / UPDATE в транзакции с обработкой ошибок и ROLLBACK
# =============================================================================

def create_loan_in_transaction(
    conn: psycopg.Connection,
    borrower_id: int,
    loan_type_id: int,
    principal_amount: float,
    interest_rate: float,
) -> int | None:
    """
    Выполняет вставку кредитного договора внутри транзакции.
    При нарушении CHECK-ограничения или триггера (например, лимит > 50% выручки)
    перехватывает psycopg.Error и автоматически откатывает транзакцию (ROLLBACK).
    """
    try:
        with conn.transaction():
            with conn.cursor() as cur:
                cur.execute(
                    """
                    INSERT INTO loans (
                        borrower_id, loan_type_id, principal_amount, interest_rate,
                        issue_date, status, outstanding_principal, data_origin
                    )
                    VALUES (%s, %s, %s, %s, CURRENT_DATE, 'PENDING', %s, 'synthetic')
                    RETURNING loan_id;
                    """,
                    (borrower_id, loan_type_id, principal_amount, interest_rate, principal_amount),
                )
                new_loan_id = cur.fetchone()[0]
        print(f"[COMMIT] Создан тестовый кредит loan_id={new_loan_id} на сумму {principal_amount:,.2f}")
        return new_loan_id
    except psycopg.Error as exc:
        print(f"[ROLLBACK] Ошибка БД, транзакция отменена: {exc.diag.message_primary or exc}")
        return None


# =============================================================================
# 4. Выгрузка MATERIALIZED VIEW в pandas.DataFrame и сохранение в CSV
# =============================================================================

def export_risk_mart_to_csv(output_path: Path, limit: int = 50_000) -> pd.DataFrame:
    """Выгружает витрину mv_borrower_risk_mart в pandas.DataFrame и сохраняет в CSV."""
    engine = get_sqlalchemy_engine()
    query = f"SELECT * FROM mv_borrower_risk_mart ORDER BY active_debt DESC LIMIT {int(limit)};"
    df = pd.read_sql_query(query, engine)
    engine.dispose()

    output_path.parent.mkdir(parents=True, exist_ok=True)
    df.to_csv(output_path, index=False)
    print(f"[CSV] Выгружено {len(df):,} строк из mv_borrower_risk_mart -> {output_path}")
    print("      Распределение по уровням риска:", df["risk_level"].value_counts().to_dict())
    return df


# =============================================================================
# 5. Batch-загрузка данных в набор таблиц через COPY ... FROM STDIN
# =============================================================================

def batch_copy_dataframe(conn: psycopg.Connection, table_name: str, df: pd.DataFrame) -> int:
    """Универсальная быстрая batch-загрузка DataFrame в таблицу PostgreSQL через COPY."""
    if df.empty:
        return 0
    cols = ", ".join(df.columns)
    buf = io.StringIO()
    df.to_csv(buf, index=False, header=False, na_rep="")
    buf.seek(0)
    with conn.cursor() as cur:
        with cur.copy(f"COPY {table_name} ({cols}) FROM STDIN WITH (FORMAT csv, NULL '')") as copy:
            while chunk := buf.read(1 << 20):
                copy.write(chunk)
    return len(df)


# =============================================================================
# 6. Проверка качества данных (Data Quality): строки, пропуски, дубли
# =============================================================================

def run_data_quality_checks(conn: psycopg.Connection) -> pd.DataFrame:
    """Проверяет количество строк, NULL в ключевых полях и дубли по ключевым таблицам."""
    checks = [
        ("borrowers",         "borrower_id",    "tax_id"),
        ("loan_applications", "application_id", "declared_income"),
        ("loans",             "loan_id",        "principal_amount"),
        ("financial_reports", "report_id",      "revenue"),
        ("collaterals",       "collateral_id",  "appraised_value"),
        ("payments",          "payment_id",     "paid_amount"),
        ("bureau_loans",      "bureau_loan_id", "credit_amount"),
    ]
    results = []
    with conn.cursor() as cur:
        for table, pk_col, check_col in checks:
            cur.execute(
                f"""
                SELECT
                    COUNT(*) AS total_rows,
                    COUNT(*) FILTER (WHERE {check_col} IS NULL) AS null_count,
                    COUNT(*) - COUNT(DISTINCT {pk_col}) AS pk_duplicates
                FROM {table};
                """
            )
            total_rows, null_count, pk_dups = cur.fetchone()
            results.append(
                {
                    "table": table,
                    "total_rows": total_rows,
                    "checked_column": check_col,
                    "null_count": null_count,
                    "pk_duplicates": pk_dups,
                }
            )
    dq_df = pd.DataFrame(results)
    print("\n=== Отчёт о качестве данных (Data Quality) ===")
    print(dq_df.to_string(index=False))
    return dq_df


# =============================================================================
# 7. Паттерн работы с СУБД: переливка через staging-таблицу + атомарный UPSERT
#    (по документу «паттерны_переливка_и_версионирование.md»)
# =============================================================================

def upsert_financial_reports_via_staging(
    conn: psycopg.Connection,
    incoming_df: pd.DataFrame,
) -> tuple[int, int]:
    """
    Паттерн Staging -> Atomic UPSERT:
    1. Создаёт временную staging-таблицу stg_financial_reports (ON COMMIT DROP).
    2. Заливает входящий батч через быстрый COPY.
    3. Атомарно переливает данные в financial_reports с обновлением существующих
       записей по уникальному ключу (borrower_id, report_year).
    """
    with conn.transaction():
        with conn.cursor() as cur:
            cur.execute(
                """
                CREATE TEMP TABLE stg_financial_reports (
                    borrower_id BIGINT,
                    report_year SMALLINT,
                    revenue     NUMERIC(15, 2),
                    net_profit  NUMERIC(15, 2),
                    data_origin VARCHAR(12)
                ) ON COMMIT DROP;
                """
            )
            staged = batch_copy_dataframe(conn, "stg_financial_reports", incoming_df)
            cur.execute(
                """
                INSERT INTO financial_reports (borrower_id, report_year, revenue, net_profit, data_origin)
                SELECT borrower_id, report_year, revenue, net_profit, data_origin
                FROM stg_financial_reports
                ON CONFLICT (borrower_id, report_year)
                DO UPDATE SET
                    revenue     = EXCLUDED.revenue,
                    net_profit  = EXCLUDED.net_profit,
                    data_origin = EXCLUDED.data_origin;
                """
            )
            affected = cur.rowcount
    print(f"[PATTERN: Staging->UPSERT] Загружено в staging: {staged}, применено в financial_reports: {affected}")
    return staged, affected


# =============================================================================
# Демонстрационный запуск всех 7 пунктов
# =============================================================================

def main() -> None:
    with get_connection() as conn:
        # Возьмём реального первого заёмщика из БД
        with conn.cursor() as cur:
            sample_borrower_id = cur.execute("SELECT borrower_id FROM borrowers ORDER BY borrower_id LIMIT 1;").fetchone()[0]
            sample_loan_type_id = cur.execute("SELECT loan_type_id FROM loan_types ORDER BY loan_type_id LIMIT 1;").fetchone()[0]

        # Пункт 2: параметризованный SELECT
        profile = get_borrower_profile(conn, sample_borrower_id)
        print("\n=== Пункт 2: Параметризованный SELECT ===")
        print(profile)

        # Пункт 3: транзакция + демонстрация ROLLBACK на некорректной сумме
        print("\n=== Пункт 3: Транзакция и ROLLBACK ===")
        create_loan_in_transaction(conn, sample_borrower_id, sample_loan_type_id, principal_amount=-5000.0, interest_rate=15.0)
        created_id = create_loan_in_transaction(conn, sample_borrower_id, sample_loan_type_id, principal_amount=10000.0, interest_rate=15.0)
        if created_id is not None:
            # Убираем тестовую запись после проверки, чтобы не засорять реальную БД
            with conn.transaction():
                conn.execute("DELETE FROM loans WHERE loan_id = %s;", (created_id,))
            print(f"[CLEANUP] Тестовый кредит loan_id={created_id} удалён.")

        # Пункт 6: проверка качества данных
        run_data_quality_checks(conn)

        # Пункт 5 + 7: batch-загрузка в staging + атомарный UPSERT (переливка)
        print("\n=== Пункт 5 и 7: Batch COPY + Паттерн Staging -> UPSERT ===")
        sample_batch = pd.DataFrame(
            [
                {
                    "borrower_id": sample_borrower_id,
                    "report_year": 2026,
                    "revenue": 5_200_000.00,
                    "net_profit": 1_350_000.00,
                    "data_origin": "synthetic",
                }
            ]
        )
        upsert_financial_reports_via_staging(conn, sample_batch)

    # Пункт 4: выгрузка MATERIALIZED VIEW в pandas -> CSV
    print("\n=== Пункт 4: Выгрузка MATERIALIZED VIEW в pandas -> CSV ===")
    export_risk_mart_to_csv(Path("exports/borrower_risk_mart.csv"), limit=50_000)


if __name__ == "__main__":
    main()