-- =============================================================================
-- Файл: sql/triggers_functions.sql
-- Ответственный: Администратор БД (Этап 4, дедлайн: День 7)
-- Описание: PL/pgSQL функция оценки риска, триггер лимита 50% выручки,
--           таблица и триггер аудита (JSONB), запросы статистики PostgreSQL.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Функция оценки кредитного риска (HIGH / MEDIUM / LOW) по долгу к выручке
-- -----------------------------------------------------------------------------
-- CREATE OR REPLACE FUNCTION fn_calculate_credit_risk(p_borrower_id BIGINT)
-- RETURNS VARCHAR AS $$
-- ...
-- $$ LANGUAGE plpgsql;


-- -----------------------------------------------------------------------------
-- 2. Триггер BEFORE INSERT OR UPDATE: сумма кредита <= 50% выручки за прошлый год
-- -----------------------------------------------------------------------------
-- CREATE OR REPLACE FUNCTION fn_check_loan_limit()
-- RETURNS TRIGGER AS $$
-- ...
-- $$ LANGUAGE plpgsql;


-- -----------------------------------------------------------------------------
-- 3. Таблица audit_log и универсальный триггер аудита (JSONB)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS audit_log (
    audit_id    BIGSERIAL PRIMARY KEY,
    changed_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    changed_by  TEXT        NOT NULL DEFAULT CURRENT_USER,
    table_name  TEXT        NOT NULL,
    operation   VARCHAR(10) NOT NULL CHECK (operation IN ('INSERT', 'UPDATE', 'DELETE')),
    old_data    JSONB,
    new_data    JSONB
);

-- TODO: реализовать fn_audit_trigger() и повесить AFTER INSERT OR UPDATE OR DELETE
-- на таблицы с ПДн и коммерческой тайной.


-- -----------------------------------------------------------------------------
-- 4. SQL-запросы для сбора подробной статистики PostgreSQL
-- Требуемые расширения: CREATE EXTENSION IF NOT EXISTS pg_stat_statements;
-- -----------------------------------------------------------------------------

-- 4.1. Самые частые и ресурсоёмкие запросы (pg_stat_statements)
/*
SELECT
    query,
    calls,
    ROUND(total_exec_time::numeric, 2) AS total_ms,
    ROUND(mean_exec_time::numeric, 2)  AS mean_ms,
    rows
FROM pg_stat_statements
ORDER BY total_exec_time DESC
LIMIT 10;
*/

-- 4.2. Использование таблиц (pg_stat_user_tables)
/*
SELECT relname, seq_scan, idx_scan, n_live_tup, n_dead_tup
FROM pg_stat_user_tables
ORDER BY seq_scan DESC;
*/

-- 4.3. Использование индексов (pg_stat_user_indexes)
/*
SELECT relname AS table_name, indexrelname AS index_name, idx_scan, idx_tup_read, idx_tup_fetch
FROM pg_stat_user_indexes
ORDER BY idx_scan DESC;
*/

-- 4.4. Использование диска
/*
SELECT
    relname AS table_name,
    pg_size_pretty(pg_total_relation_size(relid)) AS total_size,
    pg_size_pretty(pg_relation_size(relid))       AS table_size,
    pg_size_pretty(pg_indexes_size(relid))        AS indexes_size
FROM pg_catalog.pg_statio_user_tables
ORDER BY pg_total_relation_size(relid) DESC;
*/
