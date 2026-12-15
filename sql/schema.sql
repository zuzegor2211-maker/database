-- =============================================================================
-- Файл: sql/schema.sql
-- Проект: Кредитная база данных (Home Credit Default Risk)
-- Описание: DDL-скрипт создания 16 предметных таблиц + audit_log строго по
--           docs/diagrams/er_diagram.png и docs/analysis/data_map.md.
-- Ограничения: PRIMARY KEY, FOREIGN KEY, NOT NULL, UNIQUE, CHECK.
-- =============================================================================

BEGIN;

-- -----------------------------------------------------------------------------
-- 1. Справочники и корневые сущности
-- 

-----------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS borrowers (
    borrower_id BIGSERIAL PRIMARY KEY,
    full_name   VARCHAR(255),
    tax_id      VARCHAR(12) UNIQUE
);

CREATE TABLE IF NOT EXISTS loan_types (
    loan_type_id  SMALLSERIAL PRIMARY KEY,
    source_system VARCHAR(12)  NOT NULL CHECK (source_system IN ('home_credit', 'bureau', 'synthetic')),
    type_name     VARCHAR(100) NOT NULL,
    CONSTRAINT uq_loan_types_source_name UNIQUE (source_system, type_name)
);

CREATE TABLE IF NOT EXISTS guarantors (
    guarantor_id BIGSERIAL PRIMARY KEY,
    full_name    VARCHAR(255) NOT NULL,
    tax_id       VARCHAR(12)  UNIQUE,
    data_origin  VARCHAR(12)  NOT NULL DEFAULT 'synthetic' CHECK (data_origin IN ('dataset', 'synthetic'))
);

-- -----------------------------------------------------------------------------
-- 2. Финансовая отчётность и текущие заявки
-- -----------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS financial_reports (
    report_id   BIGSERIAL PRIMARY KEY,
    borrower_id BIGINT         NOT NULL REFERENCES borrowers(borrower_id) ON DELETE RESTRICT,
    report_year SMALLINT       NOT NULL CHECK (report_year BETWEEN 1990 AND 2100),
    revenue     NUMERIC(15, 2) NOT NULL CHECK (revenue >= 0),
    net_profit  NUMERIC(15, 2) NOT NULL,
    data_origin VARCHAR(12)    NOT NULL DEFAULT 'synthetic' CHECK (data_origin IN ('dataset', 'synthetic')),
    CONSTRAINT uq_financial_reports_borrower_year UNIQUE (borrower_id, report_year)
);

CREATE TABLE IF NOT EXISTS loan_applications (
    application_id  BIGINT PRIMARY KEY,
    borrower_id     BIGINT         NOT NULL REFERENCES borrowers(borrower_id) ON DELETE RESTRICT,
    loan_type_id    SMALLINT       NOT NULL REFERENCES loan_types(loan_type_id) ON DELETE RESTRICT,
    birth_day_offset INTEGER       NOT NULL CHECK (birth_day_offset <= 0),
    income_type     VARCHAR(50)    NOT NULL,
    declared_income NUMERIC(16, 3) NOT NULL CHECK (declared_income >= 0),
    credit_amount   NUMERIC(16, 3) NOT NULL CHECK (credit_amount >= 0),
    annuity_amount  NUMERIC(16, 3) CHECK (annuity_amount IS NULL OR annuity_amount >= 0),
    source_split    VARCHAR(5)     NOT NULL CHECK (source_split IN ('train', 'test')),
    target          BOOLEAN
);

-- -----------------------------------------------------------------------------
-- 3. Предыдущие заявки, кредитные договоры и их происхождение
-- -----------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS previous_applications (
    previous_application_id BIGINT PRIMARY KEY,
    application_id          BIGINT         NOT NULL REFERENCES loan_applications(application_id) ON DELETE RESTRICT,
    loan_type_id            SMALLINT       NOT NULL REFERENCES loan_types(loan_type_id) ON DELETE RESTRICT,
    requested_amount        NUMERIC(16, 3) NOT NULL CHECK (requested_amount >= 0),
    credit_amount           NUMERIC(16, 3) CHECK (credit_amount IS NULL OR credit_amount >= 0),
    application_status      VARCHAR(24)    NOT NULL,
    decision_day_offset     INTEGER        NOT NULL
);

CREATE TABLE IF NOT EXISTS loans (
    loan_id               BIGSERIAL PRIMARY KEY,
    borrower_id           BIGINT         NOT NULL REFERENCES borrowers(borrower_id) ON DELETE RESTRICT,
    loan_type_id          SMALLINT       NOT NULL REFERENCES loan_types(loan_type_id) ON DELETE RESTRICT,
    principal_amount      NUMERIC(16, 3) CHECK (principal_amount IS NULL OR principal_amount >= 0),
    interest_rate         NUMERIC(5, 2)  CHECK (interest_rate IS NULL OR (interest_rate >= 0 AND interest_rate <= 100)),
    issue_date            DATE,
    status                VARCHAR(20)    NOT NULL CHECK (LENGTH(TRIM(status)) > 0),
    outstanding_principal NUMERIC(15, 2) CHECK (outstanding_principal IS NULL OR outstanding_principal >= 0),
    data_origin           VARCHAR(12)    NOT NULL DEFAULT 'dataset' CHECK (data_origin IN ('dataset', 'synthetic'))
);

CREATE TABLE IF NOT EXISTS loan_origins (
    loan_id                 BIGINT PRIMARY KEY REFERENCES loans(loan_id) ON DELETE CASCADE,
    previous_application_id BIGINT NOT NULL UNIQUE REFERENCES previous_applications(previous_application_id) ON DELETE RESTRICT
);

-- -----------------------------------------------------------------------------
-- 4. Залоги и поручители (учебные таблицы)
-- -----------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS collaterals (
    collateral_id   BIGSERIAL PRIMARY KEY,
    loan_id         BIGINT         NOT NULL REFERENCES loans(loan_id) ON DELETE CASCADE,
    collateral_type VARCHAR(40)    NOT NULL,
    appraised_value NUMERIC(15, 2) NOT NULL CHECK (appraised_value >= 0),
    appraisal_date  DATE           NOT NULL,
    data_origin     VARCHAR(12)    NOT NULL DEFAULT 'synthetic' CHECK (data_origin IN ('dataset', 'synthetic'))
);

CREATE TABLE IF NOT EXISTS loan_guarantors (
    loan_id          BIGINT         NOT NULL REFERENCES loans(loan_id) ON DELETE CASCADE,
    guarantor_id     BIGINT         NOT NULL REFERENCES guarantors(guarantor_id) ON DELETE RESTRICT,
    guarantee_amount NUMERIC(15, 2) NOT NULL CHECK (guarantee_amount > 0),
    PRIMARY KEY (loan_id, guarantor_id)
);

-- -----------------------------------------------------------------------------
-- 5. График взносов, платежи и ежемесячные балансы Home Credit
-- -----------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS loan_installments (
    installment_id      BIGSERIAL PRIMARY KEY,
    loan_id             BIGINT         NOT NULL REFERENCES loans(loan_id) ON DELETE CASCADE,
    installment_version SMALLINT       NOT NULL CHECK (installment_version >= 0),
    installment_number  SMALLINT       NOT NULL CHECK (installment_number >= 0),
    due_day_offset      INTEGER        NOT NULL,
    scheduled_amount    NUMERIC(16, 3) NOT NULL CHECK (scheduled_amount >= 0),
    CONSTRAINT uq_loan_installments_ver_num UNIQUE (loan_id, installment_version, installment_number)
);

CREATE TABLE IF NOT EXISTS payments (
    payment_id        BIGSERIAL PRIMARY KEY,
    installment_id    BIGINT         NOT NULL REFERENCES loan_installments(installment_id) ON DELETE CASCADE,
    paid_day_offset   INTEGER        NOT NULL,
    paid_amount       NUMERIC(16, 3) NOT NULL CHECK (paid_amount >= 0),
    source_part       SMALLINT       NOT NULL CHECK (source_part >= 0),
    source_row_number BIGINT         NOT NULL CHECK (source_row_number >= 0),
    CONSTRAINT uq_payments_source_row UNIQUE (source_part, source_row_number)
);

CREATE TABLE IF NOT EXISTS pos_cash_monthly_balances (
    loan_id                BIGINT      NOT NULL REFERENCES loans(loan_id) ON DELETE CASCADE,
    month_offset           SMALLINT    NOT NULL CHECK (month_offset <= 0),
    contract_status        VARCHAR(24) NOT NULL,
    remaining_installments SMALLINT    CHECK (remaining_installments IS NULL OR remaining_installments >= 0),
    days_past_due          INTEGER     NOT NULL CHECK (days_past_due >= 0),
    PRIMARY KEY (loan_id, month_offset)
);

CREATE TABLE IF NOT EXISTS card_monthly_balances (
    loan_id        BIGINT         NOT NULL REFERENCES loans(loan_id) ON DELETE CASCADE,
    month_offset   SMALLINT       NOT NULL CHECK (month_offset <= 0),
    balance_amount NUMERIC(16, 3) NOT NULL,
    credit_limit   NUMERIC(16, 3) NOT NULL CHECK (credit_limit >= 0),
    days_past_due  INTEGER        NOT NULL CHECK (days_past_due >= 0),
    PRIMARY KEY (loan_id, month_offset)
);

-- -----------------------------------------------------------------------------
-- 6. Кредиты из кредитного бюро и их помесячные статусы
-- -----------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS bureau_loans (
    bureau_loan_id     BIGINT PRIMARY KEY,
    application_id     BIGINT         NOT NULL REFERENCES loan_applications(application_id) ON DELETE RESTRICT,
    loan_type_id       SMALLINT       NOT NULL REFERENCES loan_types(loan_type_id) ON DELETE RESTRICT,
    credit_status      VARCHAR(24)    NOT NULL,
    currency_code      VARCHAR(20)    NOT NULL,
    credit_day_offset  INTEGER        NOT NULL,
    credit_amount      NUMERIC(16, 3) CHECK (credit_amount IS NULL OR credit_amount >= 0),
    outstanding_amount NUMERIC(16, 3),
    overdue_amount     NUMERIC(16, 3) NOT NULL CHECK (overdue_amount >= 0)
);

CREATE TABLE IF NOT EXISTS bureau_monthly_statuses (
    bureau_loan_id BIGINT   NOT NULL REFERENCES bureau_loans(bureau_loan_id) ON DELETE CASCADE,
    month_offset   SMALLINT NOT NULL CHECK (month_offset <= 0),
    status_code    CHAR(1)  NOT NULL,
    PRIMARY KEY (bureau_loan_id, month_offset)
);

-- -----------------------------------------------------------------------------
-- 7. Служебный журнал аудита (используется триггерами Администратора на Этапе 4)
-- -----------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS audit_log (
    audit_id   BIGSERIAL PRIMARY KEY,
    changed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    changed_by TEXT        NOT NULL DEFAULT CURRENT_USER,
    table_name TEXT        NOT NULL,
    operation  VARCHAR(10) NOT NULL CHECK (operation IN ('INSERT', 'UPDATE', 'DELETE')),
    old_data   JSONB,
    new_data   JSONB
);

-- -----------------------------------------------------------------------------
-- 8. Индексы (базовый B-tree индекс + 3 целевых индекса Этапа 7)
-- -----------------------------------------------------------------------------

CREATE INDEX IF NOT EXISTS idx_loans_borrower_id ON loans (borrower_id);

-- BENCHMARK_INDEXES_BEGIN
-- Последний год, затем первые пять прибылей. ID задаёт порядок при совпадении.
CREATE INDEX IF NOT EXISTS ix_profit_year ON financial_reports
    (report_year DESC, net_profit DESC, borrower_id);
-- Для ранжирования по долгу нужны только открытые кредиты.
CREATE INDEX IF NOT EXISTS ix_active_debt ON loans (borrower_id)
    INCLUDE (outstanding_principal) WHERE status = 'ACTIVE';
-- Последние 25 месяцев, включая базу для расчёта изменения.
CREATE INDEX IF NOT EXISTS ix_issuance ON loans (issue_date DESC)
    INCLUDE (principal_amount) WHERE issue_date IS NOT NULL;
-- BENCHMARK_INDEXES_END

COMMIT;