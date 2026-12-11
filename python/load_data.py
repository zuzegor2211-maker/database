"""
Компактный и быстрый batch-загрузчик Home Credit (Parquet) в PostgreSQL.
Использует pandas + psycopg 3 COPY ... FROM STDIN WITH (FORMAT csv).

Запуск:
    python python/load_data.py --data-dir ../datasets/home-credit
    (по умолчанию грузит ~6-7M строк; для всех 58M строк добавьте --full)
"""

import argparse
import io
import os
import time
from pathlib import Path

import numpy as np
import pandas as pd
import psycopg
import pyarrow.parquet as pq
from dotenv import load_dotenv

load_dotenv()

TABLES = [
    "borrowers", "loan_types", "guarantors", "financial_reports",
    "loan_applications", "previous_applications", "loans", "loan_origins",
    "collaterals", "loan_guarantors", "loan_installments", "payments",
    "pos_cash_monthly_balances", "card_monthly_balances",
    "bureau_loans", "bureau_monthly_statuses",
]


def get_conn() -> psycopg.Connection:
    return psycopg.connect(
        host=os.getenv("DB_HOST", "127.0.0.1"),
        port=int(os.getenv("DB_PORT", "5434")),
        dbname=os.getenv("DB_NAME", "project_db"),
        user=os.getenv("DB_USER", "student"),
        password=os.getenv("DB_PASSWORD", ""),
    )


def find_files(data_dir: Path, keyword: str, exclude: str = "") -> list[Path]:
    files = sorted(
        p for p in data_dir.rglob("*.parquet")
        if (keyword in p.parent.name.lower() or keyword in p.stem.lower())
        and (not exclude or (exclude not in p.parent.name.lower() and exclude not in p.stem.lower()))
    )
    if not files:
        raise FileNotFoundError(f"Parquet для '{keyword}' не найден в {data_dir}")
    return files


def iter_parquet(files: list[Path], cols: list[str], batch_size: int = 200_000):
    for part_idx, fp in enumerate(files):
        offset = 0
        for batch in pq.ParquetFile(fp).iter_batches(batch_size=batch_size, columns=cols):
            df = batch.to_pandas()
            yield part_idx, offset, df
            offset += len(df)


def copy_df(cur: psycopg.Cursor, table: str, df: pd.DataFrame) -> int:
    if df.empty:
        return 0
    cols = ", ".join(df.columns)
    buf = io.StringIO()
    df.to_csv(buf, index=False, header=False, na_rep="")
    buf.seek(0)
    with cur.copy(f"COPY {table} ({cols}) FROM STDIN WITH (FORMAT csv, NULL '')") as copy:
        while chunk := buf.read(1 << 20):
            copy.write(chunk)
    return len(df)


def load_core(conn: psycopg.Connection, data_dir: Path):
    """1. loan_types, borrowers, loan_applications, financial_reports."""
    cols_tr = ["SK_ID_CURR", "NAME_CONTRACT_TYPE", "DAYS_BIRTH", "NAME_INCOME_TYPE",
               "AMT_INCOME_TOTAL", "AMT_CREDIT", "AMT_ANNUITY", "TARGET"]
    tr = pd.concat([d for _, _, d in iter_parquet(find_files(data_dir, "application_train"), cols_tr)], ignore_index=True)
    tr["source_split"] = "train"
    te = pd.concat([d for _, _, d in iter_parquet(find_files(data_dir, "application_test"), cols_tr[:-1])], ignore_index=True)
    te["TARGET"], te["source_split"] = np.nan, "test"
    apps = pd.concat([tr, te], ignore_index=True).drop_duplicates("SK_ID_CURR")

    hc_types = set(apps["NAME_CONTRACT_TYPE"].dropna().astype(str))
    for _, _, d in iter_parquet(find_files(data_dir, "previous_application"), ["NAME_CONTRACT_TYPE"]):
        hc_types.update(d["NAME_CONTRACT_TYPE"].dropna().astype(str))
    b_types = set()
    for _, _, d in iter_parquet(find_files(data_dir, "bureau", exclude="balance"), ["CREDIT_TYPE"]):
        b_types.update(d["CREDIT_TYPE"].dropna().astype(str))

    with conn.cursor() as cur:
        lt_df = pd.DataFrame(
            [("home_credit", t) for t in sorted(hc_types)] + [("bureau", t) for t in sorted(b_types)],
            columns=["source_system", "type_name"],
        )
        copy_df(cur, "loan_types", lt_df)
        cur.execute("SELECT loan_type_id, source_system, type_name FROM loan_types;")
        lt_map = {(src, name): i for i, src, name in cur.fetchall()}

        ids = apps["SK_ID_CURR"].astype("int64")
        copy_df(cur, "borrowers", pd.DataFrame({
            "borrower_id": ids,
            "full_name": "Заёмщик #" + ids.astype(str),
            "tax_id": (770_000_000_000 + ids).astype(str),
        }))

        copy_df(cur, "loan_applications", pd.DataFrame({
            "application_id": ids,
            "borrower_id": ids,
            "loan_type_id": apps["NAME_CONTRACT_TYPE"].astype(str).map(lambda x: lt_map[("home_credit", x)]),
            "birth_day_offset": apps["DAYS_BIRTH"].astype("int64"),
            "income_type": apps["NAME_INCOME_TYPE"].astype(str).str.slice(0, 50),
            "declared_income": apps["AMT_INCOME_TOTAL"].clip(lower=0).round(3),
            "credit_amount": apps["AMT_CREDIT"].clip(lower=0).round(3),
            "annuity_amount": apps["AMT_ANNUITY"].clip(lower=0).round(3),
            "source_split": apps["source_split"],
            "target": apps["TARGET"].map({0: "false", 1: "true"}),
        }))

        rng = np.random.default_rng(42)
        rev = np.round(np.maximum(apps["AMT_INCOME_TOTAL"].to_numpy(float) * rng.uniform(8, 15, len(apps)), 100_000), 2)
        copy_df(cur, "financial_reports", pd.DataFrame({
            "borrower_id": ids, "report_year": 2025, "revenue": rev,
            "net_profit": np.round(rev * rng.uniform(0.10, 0.35, len(apps)), 2), "data_origin": "synthetic",
        }))
    conn.commit()
    return set(ids.tolist()), lt_map


def load_loans_and_synthetic(conn: psycopg.Connection, data_dir: Path, valid_apps: set[int], lt_map: dict):
    """2. guarantors, previous_applications, loans, loan_origins, collaterals, loan_guarantors."""
    cols = ["SK_ID_PREV", "SK_ID_CURR", "NAME_CONTRACT_TYPE", "AMT_APPLICATION",
            "AMT_CREDIT", "NAME_CONTRACT_STATUS", "DAYS_DECISION"]
    prev_to_loan: dict[int, int] = {}
    next_loan_id, rng = 1, np.random.default_rng(101)
    c_types = np.array(["Недвижимость", "Автомобиль", "Депозит", "Оборудование"])

    with conn.cursor() as cur:
        g_ids = np.arange(1, 20_001, dtype=np.int64)
        copy_df(cur, "guarantors", pd.DataFrame({
            "guarantor_id": g_ids, "full_name": [f"Поручитель #{i}" for i in g_ids],
            "tax_id": (780_000_000_000 + g_ids).astype(str), "data_origin": "synthetic",
        }))

        for _, _, df in iter_parquet(find_files(data_dir, "previous_application"), cols):
            df = df[df["SK_ID_CURR"].isin(valid_apps)].copy()
            if df.empty:
                continue
            df["lt_id"] = df["NAME_CONTRACT_TYPE"].astype(str).map(lambda x: lt_map[("home_credit", x)])
            copy_df(cur, "previous_applications", pd.DataFrame({
                "previous_application_id": df["SK_ID_PREV"].astype("int64"),
                "application_id": df["SK_ID_CURR"].astype("int64"),
                "loan_type_id": df["lt_id"],
                "requested_amount": df["AMT_APPLICATION"].clip(lower=0).round(3),
                "credit_amount": df["AMT_CREDIT"].clip(lower=0).round(3),
                "application_status": df["NAME_CONTRACT_STATUS"].astype(str).str.slice(0, 24),
                "decision_day_offset": df["DAYS_DECISION"].astype("int64"),
            }))

            app = df[df["NAME_CONTRACT_STATUS"] == "Approved"].copy()
            if app.empty:
                conn.commit()
                continue
            n = len(app)
            l_ids = np.arange(next_loan_id, next_loan_id + n, dtype=np.int64)
            next_loan_id += n
            prev_to_loan.update(zip(app["SK_ID_PREV"].astype(int), l_ids.tolist()))

            princ = app["AMT_CREDIT"].fillna(app["AMT_APPLICATION"]).clip(lower=0).round(3).to_numpy(float)
            active = app["DAYS_DECISION"].to_numpy(int) > -730
            issue_dt = pd.Timestamp("2026-01-01") + pd.to_timedelta(np.maximum(app["DAYS_DECISION"].to_numpy(int), -3650), unit="D")

            copy_df(cur, "loans", pd.DataFrame({
                "loan_id": l_ids, "borrower_id": app["SK_ID_CURR"].astype("int64").to_numpy(),
                "loan_type_id": app["lt_id"].to_numpy(), "principal_amount": princ,
                "interest_rate": np.round(rng.uniform(11, 24, n), 2), "issue_date": issue_dt.strftime("%Y-%m-%d"),
                "status": np.where(active, "ACTIVE", "CLOSED"),
                "outstanding_principal": np.where(active, np.round(princ * rng.uniform(0.25, 0.85, n), 2), 0.0),
                "data_origin": "dataset",
            }))
            copy_df(cur, "loan_origins", pd.DataFrame({"loan_id": l_ids, "previous_application_id": app["SK_ID_PREV"].astype("int64").to_numpy()}))

            m_col = (l_ids % 5 == 0) & (princ > 0)
            if m_col.any():
                copy_df(cur, "collaterals", pd.DataFrame({
                    "loan_id": l_ids[m_col], "collateral_type": c_types[l_ids[m_col] % 4],
                    "appraised_value": np.round(princ[m_col] * rng.uniform(0.50, 1.25, int(m_col.sum())), 2),
                    "appraisal_date": (issue_dt[m_col] - pd.Timedelta(days=5)).strftime("%Y-%m-%d"), "data_origin": "synthetic",
                }))
            m_g = (l_ids % 8 == 0) & (princ > 0)
            if m_g.any():
                copy_df(cur, "loan_guarantors", pd.DataFrame({
                    "loan_id": l_ids[m_g], "guarantor_id": (l_ids[m_g] % 20_000) + 1,
                    "guarantee_amount": np.round(np.maximum(princ[m_g] * 0.5, 1.0), 2),
                }))
            conn.commit()
    return prev_to_loan


def load_bureau_and_history(conn: psycopg.Connection, data_dir: Path, valid_apps: set[int],
                            lt_map: dict, prev_to_loan: dict[int, int], limit: int | None):
    """3. bureau_loans, bureau_monthly_statuses, pos/card balances, installments, payments."""
    valid_b: set[int] = set()
    with conn.cursor() as cur:
        cols_b = ["SK_ID_BUREAU", "SK_ID_CURR", "CREDIT_TYPE", "CREDIT_ACTIVE", "CREDIT_CURRENCY",
                  "DAYS_CREDIT", "AMT_CREDIT_SUM", "AMT_CREDIT_SUM_DEBT", "AMT_CREDIT_SUM_OVERDUE"]
        for _, _, df in iter_parquet(find_files(data_dir, "bureau", exclude="balance"), cols_b):
            df = df[df["SK_ID_CURR"].isin(valid_apps)]
            if df.empty:
                continue
            valid_b.update(df["SK_ID_BUREAU"].astype(int).tolist())
            copy_df(cur, "bureau_loans", pd.DataFrame({
                "bureau_loan_id": df["SK_ID_BUREAU"].astype("int64"),
                "application_id": df["SK_ID_CURR"].astype("int64"),
                "loan_type_id": df["CREDIT_TYPE"].astype(str).map(lambda x: lt_map[("bureau", x)]),
                "credit_status": df["CREDIT_ACTIVE"].astype(str).str.slice(0, 24),
                "currency_code": df["CREDIT_CURRENCY"].astype(str).str.slice(0, 20),
                "credit_day_offset": df["DAYS_CREDIT"].astype("int64"),
                "credit_amount": df["AMT_CREDIT_SUM"].clip(lower=0).round(3),
                "outstanding_amount": df["AMT_CREDIT_SUM_DEBT"].round(3),
                "overdue_amount": df["AMT_CREDIT_SUM_OVERDUE"].fillna(0).clip(lower=0).round(3),
            }))
            conn.commit()

        # Помесячные таблицы (с общим лимитом limit на таблицу)
        def load_monthly(keyword: str, cols: list[str], table: str, mapper):
            loaded = 0
            for _, _, df in iter_parquet(find_files(data_dir, keyword), cols):
                if limit is not None and loaded >= limit:
                    break
                out = mapper(df)
                if limit is not None:
                    out = out.iloc[: limit - loaded]
                loaded += copy_df(cur, table, out)
                conn.commit()

        load_monthly(
            "bureau_balance", ["SK_ID_BUREAU", "MONTHS_BALANCE", "STATUS"], "bureau_monthly_statuses",
            lambda d: pd.DataFrame({
                "bureau_loan_id": d["SK_ID_BUREAU"].astype("int64"),
                "month_offset": d["MONTHS_BALANCE"].astype("int64"),
                "status_code": d["STATUS"].astype(str).str.slice(0, 1),
            })[d["SK_ID_BUREAU"].isin(valid_b)],
        )
        load_monthly(
            "pos_cash_balance", ["SK_ID_PREV", "MONTHS_BALANCE", "NAME_CONTRACT_STATUS", "CNT_INSTALMENT_FUTURE", "SK_DPD"],
            "pos_cash_monthly_balances",
            lambda d: (
                lambda f: pd.DataFrame({
                    "loan_id": f["SK_ID_PREV"].map(prev_to_loan).astype("int64"),
                    "month_offset": f["MONTHS_BALANCE"].astype("int64"),
                    "contract_status": f["NAME_CONTRACT_STATUS"].astype(str).str.slice(0, 24),
                    "remaining_installments": f["CNT_INSTALMENT_FUTURE"].clip(lower=0).round().astype("Int64"),
                    "days_past_due": f["SK_DPD"].clip(lower=0).astype("int64"),
                }).drop_duplicates(["loan_id", "month_offset"])
            )(d[d["SK_ID_PREV"].isin(prev_to_loan)]),
        )
        load_monthly(
            "credit_card_balance", ["SK_ID_PREV", "MONTHS_BALANCE", "AMT_BALANCE", "AMT_CREDIT_LIMIT_ACTUAL", "SK_DPD"],
            "card_monthly_balances",
            lambda d: (
                lambda f: pd.DataFrame({
                    "loan_id": f["SK_ID_PREV"].map(prev_to_loan).astype("int64"),
                    "month_offset": f["MONTHS_BALANCE"].astype("int64"),
                    "balance_amount": f["AMT_BALANCE"].round(3),
                    "credit_limit": f["AMT_CREDIT_LIMIT_ACTUAL"].clip(lower=0).round(3),
                    "days_past_due": f["SK_DPD"].clip(lower=0).astype("int64"),
                }).drop_duplicates(["loan_id", "month_offset"])
            )(d[d["SK_ID_PREV"].isin(prev_to_loan)]),
        )

        # loan_installments + payments
        inst_map: dict[tuple[int, int, int], int] = {}
        next_iid, n_pay = 1, 0
        cols_i = ["SK_ID_PREV", "NUM_INSTALMENT_VERSION", "NUM_INSTALMENT_NUMBER",
                  "DAYS_INSTALMENT", "DAYS_ENTRY_PAYMENT", "AMT_INSTALMENT", "AMT_PAYMENT"]
        for part_idx, offset, df in iter_parquet(find_files(data_dir, "installments_payments"), cols_i):
            if limit is not None and n_pay >= limit:
                break
            df = df[df["SK_ID_PREV"].isin(prev_to_loan)].copy()
            if df.empty:
                continue
            df["loan_id"] = df["SK_ID_PREV"].map(prev_to_loan).astype("int64")
            df["ver"] = df["NUM_INSTALMENT_VERSION"].clip(lower=0).astype("int64")
            df["num"] = df["NUM_INSTALMENT_NUMBER"].clip(lower=0).astype("int64")
            df["src_row"] = offset + np.arange(len(df), dtype=np.int64)

            keys = list(zip(df["loan_id"], df["ver"], df["num"]))
            new_inst, iids = [], []
            for k, due, amt in zip(keys, df["DAYS_INSTALMENT"].astype(int), df["AMT_INSTALMENT"].clip(lower=0).round(3)):
                iid = inst_map.get(k)
                if iid is None:
                    iid = next_iid
                    next_iid += 1
                    inst_map[k] = iid
                    new_inst.append((iid, k[0], k[1], k[2], due, amt))
                iids.append(iid)
            df["installment_id"] = iids

            if new_inst:
                copy_df(cur, "loan_installments", pd.DataFrame(
                    new_inst, columns=["installment_id", "loan_id", "installment_version",
                                       "installment_number", "due_day_offset", "scheduled_amount"],
                ))
            paid = df[df["DAYS_ENTRY_PAYMENT"].notna() & df["AMT_PAYMENT"].notna()]
            if limit is not None:
                paid = paid.iloc[: limit - n_pay]
            n_pay += copy_df(cur, "payments", pd.DataFrame({
                "installment_id": paid["installment_id"].astype("int64"),
                "paid_day_offset": paid["DAYS_ENTRY_PAYMENT"].astype("int64"),
                "paid_amount": paid["AMT_PAYMENT"].clip(lower=0).round(3),
                "source_part": part_idx,
                "source_row_number": paid["src_row"].astype("int64"),
            }))
            conn.commit()


def main() -> None:
    p = argparse.ArgumentParser(description="Быстрая batch-загрузка Home Credit Parquet в PostgreSQL")
    p.add_argument("--data-dir", type=Path, default=Path("../datasets/home-credit"))
    p.add_argument("--limit-large", type=int, default=500_000)
    p.add_argument("--full", action="store_true")
    args = p.parse_args()
    limit, t0 = (None if args.full else args.limit_large), time.perf_counter()

    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(f"TRUNCATE TABLE {', '.join(reversed(TABLES))} RESTART IDENTITY CASCADE;")
        conn.commit()

        valid_apps, lt_map = load_core(conn, args.data_dir)
        prev_to_loan = load_loans_and_synthetic(conn, args.data_dir, valid_apps, lt_map)
        load_bureau_and_history(conn, args.data_dir, valid_apps, lt_map, prev_to_loan, limit)

        with conn.cursor() as cur:
            for tbl, col in [("borrowers", "borrower_id"), ("loan_types", "loan_type_id"),
                             ("guarantors", "guarantor_id"), ("financial_reports", "report_id"),
                             ("loans", "loan_id"), ("collaterals", "collateral_id"),
                             ("loan_installments", "installment_id"), ("payments", "payment_id")]:
                cur.execute(f"SELECT setval(pg_get_serial_sequence('{tbl}', '{col}'), COALESCE((SELECT MAX({col}) FROM {tbl}), 1));")
            conn.commit()

            total = 0
            print("Итоговое количество строк в БД ===")
            for tbl in TABLES:
                cnt = cur.execute(f"SELECT COUNT(*) FROM {tbl};").fetchone()[0]
                total += cnt
                print(f"  {tbl:28s}: {cnt:>12,}")
            print(f"  {'ИТОГО':28s}: {total:>12,}")

    print(f"\nГотово за {time.perf_counter() - t0:.1f} сек.")


if __name__ == "__main__":
    main()