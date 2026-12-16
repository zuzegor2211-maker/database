-- Только для отдельной учебной БД и чистого кластера. Запуск от владельца развёртывания.
BEGIN;
DO $$
DECLARE r text;
BEGIN
    FOREACH r IN ARRAY ARRAY['credit_analyst','credit_operator','loan_committee','db_admin','audit_writer']
    LOOP
        IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname=r) THEN
            EXECUTE format('CREATE ROLE %I NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT', r);
        ELSIF EXISTS (SELECT FROM pg_roles WHERE rolname=r AND
            (rolcanlogin OR rolsuper OR rolcreatedb OR rolcreaterole OR rolreplication OR rolbypassrls)) THEN
            RAISE EXCEPTION 'Обнаружена посторонняя привилегированная роль %', r;
        END IF;
    END LOOP;
    -- Витрина mv_borrower_risk_mart содержит индивидуальные borrower_id, поэтому закрыта от аналитика по access_matrix.md.
END;
$$;

REVOKE ALL ON SCHEMA public FROM PUBLIC;
GRANT USAGE ON SCHEMA public TO credit_analyst, credit_operator, loan_committee, audit_writer;
GRANT USAGE, CREATE ON SCHEMA public TO db_admin;

REVOKE ALL ON ALL TABLES IN SCHEMA public FROM PUBLIC, credit_analyst, credit_operator, loan_committee;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM PUBLIC, credit_analyst, credit_operator, loan_committee;

GRANT SELECT ON public.v_borrowers_anonymized TO credit_analyst, loan_committee;

GRANT SELECT ON public.loans, public.loan_installments, public.loan_types TO credit_operator;
GRANT SELECT ON public.borrowers, public.loan_applications TO credit_operator;
GRANT SELECT, INSERT ON public.payments TO credit_operator;
GRANT INSERT (full_name, tax_id) ON public.borrowers TO credit_operator;
GRANT INSERT (application_id, borrower_id, loan_type_id, birth_day_offset, income_type,
              declared_income, credit_amount, annuity_amount, source_split)
    ON public.loan_applications TO credit_operator;
GRANT UPDATE (full_name, tax_id) ON public.borrowers TO credit_operator;
GRANT UPDATE (loan_type_id, birth_day_offset, income_type, declared_income, credit_amount, annuity_amount)
    ON public.loan_applications TO credit_operator;
GRANT UPDATE (paid_day_offset, paid_amount) ON public.payments TO credit_operator;
GRANT USAGE ON SEQUENCE public.borrowers_borrower_id_seq, public.payments_payment_id_seq TO credit_operator;

GRANT SELECT ON public.loans, public.collaterals, public.financial_reports, public.loan_types TO loan_committee;
GRANT UPDATE (status) ON public.loans TO loan_committee;

REVOKE ALL ON public.audit_log FROM PUBLIC, db_admin, audit_writer;
GRANT SELECT ON public.audit_log TO db_admin;
GRANT INSERT (changed_by, table_name, operation, old_data, new_data) ON public.audit_log TO audit_writer;
GRANT USAGE ON SEQUENCE public.audit_log_audit_id_seq TO audit_writer;

ALTER DEFAULT PRIVILEGES FOR ROLE db_admin REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;

-- Администратор управляет данными, схемой и витринами, но не владеет журналом и триггерами.
GRANT ALL PRIVILEGES ON public.borrowers, public.guarantors, public.loans, public.loan_types,
    public.loan_applications, public.previous_applications, public.financial_reports,
    public.collaterals, public.loan_origins, public.loan_guarantors, public.bureau_loans,
    public.bureau_monthly_statuses, public.card_monthly_balances, public.pos_cash_monthly_balances,
    public.loan_installments, public.payments TO db_admin;
GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public TO db_admin;
REVOKE ALL ON SEQUENCE public.audit_log_audit_id_seq FROM db_admin;
ALTER VIEW public.v_borrowers_anonymized OWNER TO db_admin;
ALTER MATERIALIZED VIEW public.mv_borrower_risk_mart OWNER TO db_admin;
GRANT EXECUTE ON FUNCTION public.fn_calculate_credit_risk(bigint) TO db_admin;
REVOKE ALL ON FUNCTION public.fn_audit_trigger(), public.fn_check_loan_limit() FROM PUBLIC;
ALTER FUNCTION public.fn_audit_trigger() OWNER TO audit_writer;
COMMIT;

-- Проверяем действие прав. Реальные отказы psql воспроизводятся в tests/denials.sql.
BEGIN;
SET LOCAL ROLE credit_analyst;
SELECT * FROM public.v_borrowers_anonymized ORDER BY 1;
DO $$
BEGIN
    IF has_table_privilege('public.borrowers','SELECT')
       OR has_table_privilege('public.loans','DELETE')
       OR has_table_privilege('public.mv_borrower_risk_mart','SELECT') THEN
        RAISE EXCEPTION 'У аналитика лишние права';
    END IF;
END;
$$;
RESET ROLE;
SET LOCAL ROLE credit_operator;
UPDATE public.payments SET paid_amount=paid_amount WHERE false;
RESET ROLE;
SET LOCAL ROLE loan_committee;
UPDATE public.loans SET status=status WHERE false;
RESET ROLE;
SET LOCAL ROLE db_admin;
SELECT COUNT(*) FROM public.audit_log;
RESET ROLE;
ROLLBACK;
