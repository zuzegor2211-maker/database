-- =============================================================================
-- Файл: sql/schema.sql
-- Ответственный: Аналитик (Этап 1, дедлайн: День 4)
-- Описание: DDL-скрипт создания таблиц (минимум 8), ограничений и базовых индексов.
-- Требования: PRIMARY KEY, FOREIGN KEY, NOT NULL, UNIQUE, CHECK, >= 1 B-tree индекс.
-- =============================================================================

-- TODO: Замените примерный каркас ниже на вашу полную нормализованную схему (>= 8 таблиц).

/*
CREATE TABLE IF NOT EXISTS borrowers (
    borrower_id   BIGSERIAL PRIMARY KEY,
    full_name     VARCHAR(255) NOT NULL,
    tax_id        VARCHAR(12)  NOT NULL UNIQUE,
    region_code   VARCHAR(10)  NOT NULL,
    created_at    TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS loan_types (
    loan_type_id  SMALLSERIAL PRIMARY KEY,
    type_name     VARCHAR(100) NOT NULL UNIQUE,
    max_term_mon  INT          NOT NULL CHECK (max_term_mon > 0)
);

CREATE TABLE IF NOT EXISTS loans (
    loan_id          BIGSERIAL PRIMARY KEY,
    borrower_id      BIGINT         NOT NULL REFERENCES borrowers(borrower_id),
    loan_type_id     SMALLINT       NOT NULL REFERENCES loan_types(loan_type_id),
    principal_amount NUMERIC(15, 2) NOT NULL CHECK (principal_amount > 0),
    interest_rate    NUMERIC(5, 2)  NOT NULL CHECK (interest_rate >= 0 AND interest_rate <= 100),
    issue_date       DATE           NOT NULL,
    status           VARCHAR(20)    NOT NULL CHECK (status IN ('ACTIVE', 'CLOSED', 'DEFAULTED', 'PENDING'))
);

-- Базовый B-tree индекс
CREATE INDEX IF NOT EXISTS idx_loans_borrower_id ON loans(borrower_id);
*/
