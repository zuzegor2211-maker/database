-- Устанавливает владелец в отдельной БД после schema.sql и queries.sql.
-- Таблица public.audit_log с двумя JSONB уже создана в schema.sql.
CREATE EXTENSION IF NOT EXISTS pg_stat_statements;
BEGIN;
CREATE OR REPLACE FUNCTION public.fn_calculate_credit_risk(p_borrower_id bigint)
RETURNS varchar LANGUAGE plpgsql STABLE SET search_path = pg_catalog, pg_temp AS $$
DECLARE
    debt numeric;
    turnover numeric;
    incomplete boolean;
BEGIN
    IF NOT EXISTS (SELECT FROM public.borrowers WHERE borrower_id = p_borrower_id) THEN
        RAISE EXCEPTION 'Нет заёмщика %', p_borrower_id USING ERRCODE = 'no_data_found';
    END IF;
    SELECT COALESCE(SUM(outstanding_principal),0), BOOL_OR(outstanding_principal IS NULL)
    INTO debt, incomplete FROM public.loans
    WHERE borrower_id = p_borrower_id AND status = 'ACTIVE';
    IF incomplete THEN RETURN 'HIGH'; END IF;
    IF debt = 0 THEN RETURN 'LOW'; END IF;
    SELECT revenue INTO turnover FROM public.financial_reports
    WHERE borrower_id = p_borrower_id AND report_year = EXTRACT(YEAR FROM CURRENT_DATE)::int - 1;
    IF COALESCE(turnover,0) <= 0 OR debt > turnover * 0.50 THEN RETURN 'HIGH'; END IF;
    IF debt >= turnover * 0.20 THEN RETURN 'MEDIUM'; END IF;
    RETURN 'LOW';
END;
$$;

-- Лимит относится к сумме одного договора. Обновление статуса погашения
-- само по себе не является новой выдачей. Активацию всё равно проверяем.
CREATE OR REPLACE FUNCTION public.fn_check_loan_limit() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
DECLARE
    turnover numeric;
    yr integer := EXTRACT(YEAR FROM CURRENT_DATE)::int - 1;
BEGIN
    IF TG_OP = 'UPDATE' AND NEW.principal_amount IS NOT DISTINCT FROM OLD.principal_amount
       AND NEW.borrower_id = OLD.borrower_id
       AND NOT (NEW.status = 'ACTIVE' AND OLD.status <> 'ACTIVE') THEN RETURN NEW; END IF;
    SELECT revenue INTO turnover FROM public.financial_reports
    WHERE borrower_id = NEW.borrower_id AND report_year = yr;
    IF COALESCE(turnover, 0) <= 0 THEN
        RAISE EXCEPTION 'Нет положительной выручки за % год', yr USING ERRCODE = 'check_violation';
    END IF;
    IF NEW.principal_amount IS NULL OR NEW.principal_amount <= 0 THEN
        RAISE EXCEPTION 'Укажите положительную сумму кредита' USING ERRCODE = 'check_violation';
    END IF;
    IF NEW.principal_amount > turnover * 0.5 THEN
        RAISE EXCEPTION 'Сумма % превышает 50%% выручки. Лимит % за % год',
            NEW.principal_amount, turnover * 0.5, yr USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS trg_loans_limit ON public.loans;
CREATE TRIGGER trg_loans_limit BEFORE INSERT OR UPDATE ON public.loans
    FOR EACH ROW EXECUTE FUNCTION public.fn_check_loan_limit();

-- После передачи функции audit_writer текущий пользователь внутри неё служебный.
-- Логин подключения и фактическую роль сохраняем раздельно в одной строке.
CREATE OR REPLACE FUNCTION public.fn_audit_trigger() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
    actor text := SESSION_USER;
    actual_role text := current_setting('role', true);
    hidden text[] := ARRAY['full_name','tax_id','passport','phone','email','address','contacts'];
BEGIN
    IF actual_role IS NOT NULL AND actual_role NOT IN ('none', SESSION_USER::text) THEN
        actor := actor || ' / ' || actual_role;
    END IF;
    INSERT INTO public.audit_log(changed_by, table_name, operation, old_data, new_data)
    VALUES (actor, TG_TABLE_NAME, TG_OP,
            CASE WHEN TG_OP <> 'INSERT' THEN to_jsonb(OLD) - hidden END,
            CASE WHEN TG_OP <> 'DELETE' THEN to_jsonb(NEW) - hidden END);
    RETURN NULL;
END;
$$;

DO $$
DECLARE t text;
BEGIN
    FOREACH t IN ARRAY ARRAY['borrowers','guarantors','loans','financial_reports','loan_applications',
      'previous_applications','loan_origins','loan_guarantors','collaterals','loan_installments',
      'payments','bureau_loans','bureau_monthly_statuses','pos_cash_monthly_balances','card_monthly_balances']
    LOOP
        EXECUTE format('DROP TRIGGER IF EXISTS %I ON public.%I', 'trg_audit_' || t, t);
        EXECUTE format('CREATE TRIGGER %I AFTER INSERT OR UPDATE OR DELETE ON public.%I
                        FOR EACH ROW EXECUTE FUNCTION public.fn_audit_trigger()', 'trg_audit_' || t, t);
    END LOOP;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.fn_check_loan_limit(), public.fn_audit_trigger(),
    public.fn_calculate_credit_risk(bigint) FROM PUBLIC;
COMMIT;

-- STATS_BEGIN
-- 1. Отдельно видны частота, общая стоимость и время одного запуска. Без текста и параметров.
SELECT queryid, calls, round(total_exec_time::numeric,2) AS total_ms,
       round(mean_exec_time::numeric,2) AS mean_ms, rows
FROM public.pg_stat_statements WHERE dbid = (SELECT oid FROM pg_database WHERE datname=current_database())
ORDER BY total_exec_time DESC LIMIT 10;

-- 2. Сравниваем чтения и изменения таблиц с числом живых и мёртвых версий.
SELECT relname, seq_scan, idx_scan, n_tup_ins, n_tup_upd, n_tup_del, n_live_tup, n_dead_tup
FROM pg_stat_user_tables WHERE schemaname='public' ORDER BY n_live_tup DESC, relname;

-- 3. Сколько раз выбирался индекс и сколько записей он отдал.
SELECT relname, indexrelname, idx_scan, idx_tup_read, idx_tup_fetch
FROM pg_stat_user_indexes WHERE schemaname='public' ORDER BY idx_scan DESC, indexrelname;

-- 4. Объём самой таблицы и общий размер с индексами, TOAST и служебными страницами.
SELECT relname, pg_size_pretty(pg_relation_size(relid)) AS heap,
       pg_size_pretty(pg_total_relation_size(relid)) AS total
FROM pg_statio_user_tables WHERE schemaname='public' ORDER BY pg_total_relation_size(relid) DESC;
