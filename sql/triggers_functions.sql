-- =============================================================================
-- Файл: sql/triggers_functions.sql
-- =============================================================================

-- 1. Функция оценки кредитного риска
CREATE OR REPLACE FUNCTION fn_calculate_credit_risk(p_borrower_id BIGINT)
RETURNS VARCHAR AS $$
DECLARE
    v_total_debt NUMERIC;
    v_annual_revenue NUMERIC;
    v_ratio NUMERIC;
BEGIN
    -- Проверяем существование заемщика (ключ borrower_id)
    IF NOT EXISTS(SELECT 1 FROM borrowers WHERE borrower_id = p_borrower_id) THEN
        RETURN 'UNKNOWN';
    END IF;

    -- Считаем сумму активных кредитов (используем principal_amount)
    SELECT COALESCE(SUM(principal_amount), 0) INTO v_total_debt
    FROM loans WHERE borrower_id = p_borrower_id AND status = 'ACTIVE';

    IF v_total_debt = 0 THEN RETURN 'LOW'; END IF;

    -- Берем выручку (колонка revenue) за прошлый год
    SELECT revenue INTO v_annual_revenue
    FROM financial_reports 
    WHERE borrower_id = p_borrower_id 
      AND report_year = EXTRACT(YEAR FROM CURRENT_DATE) - 1;

    IF v_annual_revenue IS NULL OR v_annual_revenue <= 0 THEN RETURN 'HIGH'; END IF;

    v_ratio := v_total_debt / v_annual_revenue;
    IF v_ratio > 0.5 THEN RETURN 'HIGH';
    ELSIF v_ratio > 0.3 THEN RETURN 'MEDIUM';
    ELSE RETURN 'LOW';
    END IF;
END; $$ LANGUAGE plpgsql;


-- 2. Триггер проверки лимита (50% от выручки)
CREATE OR REPLACE FUNCTION fn_check_loan_limit()
RETURNS TRIGGER AS $$
DECLARE v_annual_revenue NUMERIC;
BEGIN
    -- Берем выручку за прошлый год
    SELECT revenue INTO v_annual_revenue
    FROM financial_reports 
    WHERE borrower_id = NEW.borrower_id 
      AND report_year = EXTRACT(YEAR FROM CURRENT_DATE) - 1;

    IF v_annual_revenue IS NULL THEN
        RAISE EXCEPTION 'Отсутствует финотчетность за прошлый год для заемщика %', NEW.borrower_id USING ERRCODE = 'check_violation';
    END IF;

    IF v_annual_revenue <= 0 THEN
        RAISE EXCEPTION 'Выручка заемщика % равна нулю или отрицательна', NEW.borrower_id USING ERRCODE = 'check_violation';
    END IF;

    -- Проверка лимита
    IF NEW.principal_amount > v_annual_revenue * 0.5 THEN
        RAISE EXCEPTION 'Сумма кредита (%) превышает 50%% выручки за прошлый год (%)', NEW.principal_amount, v_annual_revenue USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END; $$ LANGUAGE plpgsql;

CREATE TRIGGER trg_loans_limit
BEFORE INSERT OR UPDATE OF principal_amount, borrower_id ON loans
FOR EACH ROW EXECUTE FUNCTION fn_check_loan_limit();


-- 3. Аудит
CREATE TABLE IF NOT EXISTS audit_log (
    audit_id    BIGSERIAL PRIMARY KEY,
    changed_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    changed_by  TEXT        NOT NULL DEFAULT CURRENT_USER,
    table_name  TEXT        NOT NULL,
    operation   VARCHAR(10) NOT NULL CHECK (operation IN ('INSERT', 'UPDATE', 'DELETE')),
    old_data    JSONB,
    new_data    JSONB
);

CREATE OR REPLACE FUNCTION fn_audit_trigger()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO audit_log (table_name, operation, new_data) VALUES (TG_TABLE_NAME, TG_OP, to_jsonb(NEW));
        RETURN NEW;
    ELSIF TG_OP = 'UPDATE' THEN
        INSERT INTO audit_log (table_name, operation, old_data, new_data) VALUES (TG_TABLE_NAME, TG_OP, to_jsonb(OLD), to_jsonb(NEW));
        RETURN NEW;
    ELSIF TG_OP = 'DELETE' THEN
        INSERT INTO audit_log (table_name, operation, old_data) VALUES (TG_TABLE_NAME, TG_OP, to_jsonb(OLD));
        RETURN OLD;
    END IF;
    RETURN NULL;
END; $$ LANGUAGE plpgsql;

CREATE TRIGGER trg_audit_borrowers AFTER INSERT OR UPDATE OR DELETE ON borrowers FOR EACH ROW EXECUTE FUNCTION fn_audit_trigger();
CREATE TRIGGER trg_audit_guarantors AFTER INSERT OR UPDATE OR DELETE ON guarantors FOR EACH ROW EXECUTE FUNCTION fn_audit_trigger();
CREATE TRIGGER trg_audit_loans AFTER INSERT OR UPDATE OR DELETE ON loans FOR EACH ROW EXECUTE FUNCTION fn_audit_trigger();
CREATE TRIGGER trg_audit_financial_reports AFTER INSERT OR UPDATE OR DELETE ON financial_reports FOR EACH ROW EXECUTE FUNCTION fn_audit_trigger();


-- 4. Запросы статистики
-- 4.1
SELECT queryid, calls, round(total_exec_time::numeric, 2) AS total_exec_ms, round(mean_exec_time::numeric, 2) AS mean_exec_ms, rows
FROM pg_stat_statements ORDER BY total_exec_time DESC LIMIT 10;

-- 4.2
SELECT relname, seq_scan, idx_scan, n_tup_ins, n_tup_upd, n_tup_del, n_live_tup, n_dead_tup, last_autovacuum
FROM pg_stat_user_tables ORDER BY n_live_tup DESC;

-- 4.3
SELECT schemaname, relname, indexrelname, idx_scan, idx_tup_read, idx_tup_fetch
FROM pg_stat_user_indexes ORDER BY idx_scan ASC;

-- 4.4
SELECT relname, pg_size_pretty(pg_total_relation_size(relid)) AS total_size, pg_size_pretty(pg_relation_size(relid)) AS table_size
FROM pg_catalog.pg_statio_user_tables ORDER BY pg_total_relation_size(relid) DESC;