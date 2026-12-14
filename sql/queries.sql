-- =============================================================================
-- Файл: sql/queries.sql
-- Проект: Кредитная база данных (Home Credit Default Risk)
-- Описание: 7 аналитических SQL-запросов, обезличенный VIEW (152-ФЗ) и
--           витрина данных MATERIALIZED VIEW + REFRESH.
-- Запускать после sql/schema.sql. Запросы 1-3 доступны кредитному комитету.
-- =============================================================================

-- =============================================================================
-- ЧАСТЬ 1: Базовые обязательные запросы (1-3) и обезличенный VIEW
-- =============================================================================

-- Запрос 1 (CTE + JOIN)
-- Цель: Найти пять заёмщиков с наибольшей чистой прибылью за последний закрытый
-- отчётный год, представленный в БД, и посчитать остаток по их непогашенным договорам.
WITH latest_year AS (
    SELECT MAX(report_year) AS report_year
    FROM public.financial_reports
    WHERE report_year < EXTRACT(YEAR FROM CURRENT_DATE)
), top_profit AS (
    SELECT fr.borrower_id, fr.report_year, fr.net_profit
    FROM public.financial_reports AS fr
    JOIN latest_year AS latest USING (report_year)
    ORDER BY fr.net_profit DESC, fr.borrower_id
    LIMIT 5
), outstanding AS (
    SELECT l.borrower_id,
           SUM(l.outstanding_principal) AS known_outstanding,
           COUNT(*) FILTER (WHERE l.outstanding_principal IS NULL) AS unknown_balances
    FROM public.loans AS l
    JOIN top_profit AS top USING (borrower_id)
    WHERE l.status IN ('ACTIVE', 'DEFAULTED')
    GROUP BY l.borrower_id
)
SELECT top.borrower_id,
       top.report_year,
       top.net_profit,
       CASE WHEN COALESCE(debt.unknown_balances, 0) = 0
            THEN COALESCE(debt.known_outstanding, 0)
       END AS total_outstanding_principal,
       COALESCE(debt.unknown_balances, 0) AS loans_with_unknown_balance
FROM top_profit AS top
LEFT JOIN outstanding AS debt USING (borrower_id)
ORDER BY top.net_profit DESC, top.borrower_id;

-- Запрос 2 (подзапрос)
-- Цель: Найти все договоры, у которых учтённые залоги покрывают менее 80% суммы кредита.
-- Отсутствие сведений о залоге в снимке Home Credit не означает нулевую стоимость.
SELECT l.loan_id,
       l.principal_amount,
       collateral.total_value AS collateral_value,
       ROUND(100 * collateral.total_value / NULLIF(l.principal_amount, 0), 2) AS coverage_pct
FROM public.loans AS l
JOIN (
    SELECT loan_id, SUM(appraised_value) AS total_value
    FROM public.collaterals
    GROUP BY loan_id
) AS collateral USING (loan_id)
WHERE l.principal_amount > 0
  AND collateral.total_value < l.principal_amount * 0.80
ORDER BY coverage_pct, l.loan_id;

-- Запрос 3 (JOIN + GROUP BY)
-- Цель: Сравнить состав портфеля по видам кредита и происхождению данных.
-- Доля DEFAULTED считается среди договоров с известным итогом или активным статусом.
SELECT lt.source_system,
       lt.type_name,
       l.data_origin,
       COUNT(*) AS loan_count,
       COUNT(l.principal_amount) AS loans_with_known_amount,
       SUM(l.principal_amount) AS known_principal_total,
       COUNT(*) FILTER (WHERE l.status = 'DEFAULTED') AS defaulted_count,
       ROUND(100.0 * COUNT(*) FILTER (WHERE l.status = 'DEFAULTED')
           / NULLIF(COUNT(*) FILTER (WHERE l.status IN ('ACTIVE', 'CLOSED', 'DEFAULTED')), 0), 2)
           AS defaulted_pct
FROM public.loans AS l
JOIN public.loan_types AS lt USING (loan_type_id)
GROUP BY lt.source_system, lt.type_name, l.data_origin
ORDER BY lt.source_system, lt.type_name, l.data_origin;

-- В старой версии была строка на каждого заёмщика. Через CREATE OR REPLACE
-- убрать её столбцы нельзя. Новую версию при повторном запуске не удаляем.
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_schema = 'public' AND table_name = 'v_borrowers_anonymized'
          AND column_name = 'borrower_hash'
    ) THEN
        DROP VIEW public.v_borrowers_anonymized;
    END IF;
END;
$$;

-- Цель: Дать аналитику сводку по заёмщикам без отдельных записей и связанных ID.
-- Порог в 10 заёмщиков относится к учебной политике, а не к норме закона.
CREATE OR REPLACE VIEW public.v_borrowers_anonymized
WITH (security_barrier = true, security_invoker = false) AS
WITH per_borrower AS (
    SELECT b.borrower_id,
           COUNT(l.loan_id) AS loan_count,
           BOOL_OR(l.status IN ('ACTIVE', 'DEFAULTED')) AS has_open_loan
    FROM public.borrowers AS b
    LEFT JOIN public.loans AS l USING (borrower_id)
    GROUP BY b.borrower_id
), cohorts AS (
    SELECT CASE
               WHEN loan_count = 0 THEN '0'
               WHEN loan_count = 1 THEN '1'
               WHEN loan_count <= 3 THEN '2-3'
               ELSE '4+'
           END AS loan_count_band,
           COUNT(*) AS borrower_count,
           COUNT(*) FILTER (WHERE has_open_loan) AS borrowers_with_open_loans
    FROM per_borrower
    GROUP BY 1
    HAVING COUNT(*) >= 10
)
SELECT loan_count_band,
       borrower_count,
       CASE WHEN LEAST(borrowers_with_open_loans, borrower_count - borrowers_with_open_loans) >= 10
            THEN ROUND(100.0 * borrowers_with_open_loans / borrower_count, 1)
       END AS open_loan_pct
FROM cohorts;

REVOKE ALL ON TABLE public.v_borrowers_anonymized FROM PUBLIC;

-- =============================================================================
-- ЧАСТЬ 2 (Разработчик): Дополнительные запросы (4-7) и MATERIALIZED VIEW
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Запрос 4 (оконная функция DENSE_RANK):
-- Цель: Проранжировать заёмщиков по объёму непогашенного долга внутри каждого
--       типа дохода (income_type) и вывести ТОП-3 наиболее закредитованных в группе.
-- -----------------------------------------------------------------------------
WITH borrower_exposure AS (
    SELECT
        la.income_type,
        l.borrower_id,
        COUNT(l.loan_id) AS active_loans,
        SUM(COALESCE(l.outstanding_principal, 0)) AS total_outstanding
    FROM loans l
    JOIN loan_applications la ON la.borrower_id = l.borrower_id
    WHERE l.status = 'ACTIVE'
    GROUP BY la.income_type, l.borrower_id
),
ranked AS (
    SELECT
        income_type,
        borrower_id,
        active_loans,
        total_outstanding,
        DENSE_RANK() OVER (PARTITION BY income_type ORDER BY total_outstanding DESC) AS debt_rank
    FROM borrower_exposure
)
SELECT
    income_type,
    debt_rank,
    borrower_id,
    active_loans,
    ROUND(total_outstanding, 2) AS total_outstanding
FROM ranked
WHERE debt_rank <= 3
ORDER BY income_type, debt_rank;

-- -----------------------------------------------------------------------------
-- Запрос 5 (оконная функция LAG — динамика по месяцам):
-- Цель: Оценить помесячную динамику выдач кредитов и изменение объёма выдачи
--       относительно предыдущего месяца (MoM %).
-- -----------------------------------------------------------------------------
WITH monthly_issuance AS (
    SELECT
        DATE_TRUNC('month', issue_date)::date AS issue_month,
        COUNT(*)                              AS loans_issued,
        SUM(COALESCE(principal_amount, 0))    AS issued_volume
    FROM loans
    WHERE issue_date IS NOT NULL
    GROUP BY DATE_TRUNC('month', issue_date)::date
)
SELECT
    issue_month,
    loans_issued,
    ROUND(issued_volume, 2) AS issued_volume,
    ROUND(LAG(issued_volume) OVER (ORDER BY issue_month), 2) AS prev_month_volume,
    ROUND(
        (issued_volume - LAG(issued_volume) OVER (ORDER BY issue_month))
        / NULLIF(LAG(issued_volume) OVER (ORDER BY issue_month), 0) * 100,
        2
    ) AS mom_growth_pct
FROM monthly_issuance
ORDER BY issue_month DESC
LIMIT 24;

-- -----------------------------------------------------------------------------
-- Запрос 6 (анализ поручителей — концентрация риска):
-- Цель: Найти ТОП-10 поручителей с наибольшей суммарной суммой поручительств
--       по активным кредитам (выявление концентрации риска).
-- -----------------------------------------------------------------------------
SELECT
    g.guarantor_id,
    COUNT(lg.loan_id)                                AS guaranteed_loans_count,
    ROUND(SUM(lg.guarantee_amount), 2)               AS total_guarantee_amount,
    ROUND(SUM(COALESCE(l.outstanding_principal, 0)), 2) AS linked_outstanding_debt
FROM guarantors g
JOIN loan_guarantors lg ON lg.guarantor_id = g.guarantor_id
JOIN loans l            ON l.loan_id = lg.loan_id
WHERE l.status = 'ACTIVE'
GROUP BY g.guarantor_id
ORDER BY total_guarantee_amount DESC
LIMIT 10;

-- -----------------------------------------------------------------------------
-- Запрос 7 (анализ просрочек по данным кредитного бюро):
-- Цель: Сравнить качество внешнего портфеля (bureau_loans) по видам кредитов:
--       доля договоров с просрочкой и суммарная просроченная задолженность.
-- -----------------------------------------------------------------------------
SELECT
    lt.type_name AS bureau_credit_type,
    COUNT(*) AS total_bureau_loans,
    COUNT(*) FILTER (WHERE bl.overdue_amount > 0) AS overdue_loans_count,
    ROUND(
        COUNT(*) FILTER (WHERE bl.overdue_amount > 0)::numeric / NULLIF(COUNT(*), 0) * 100,
        2
    ) AS overdue_share_pct,
    ROUND(SUM(bl.overdue_amount), 2) AS total_overdue_amount,
    ROUND(SUM(COALESCE(bl.outstanding_amount, 0)), 2) AS total_bureau_outstanding
FROM bureau_loans bl
JOIN loan_types lt ON lt.loan_type_id = bl.loan_type_id
GROUP BY lt.type_name
HAVING COUNT(*) >= 100
ORDER BY total_overdue_amount DESC;

-- -----------------------------------------------------------------------------
-- MATERIALIZED VIEW (витрина данных по заёмщикам, нагрузке и риску):
-- Цель: Объединить обезличенные данные заёмщиков, финансовые показатели,
--       кредитную нагрузку (внутреннюю и из бюро) и расчётный уровень риска
--       для быстрой аналитики и выгрузки в pandas (python/db_access.py).
-- Примечание: Уровень риска (HIGH / MEDIUM / LOW) соответствует формуле
--             долг / выручка из функции fn_calculate_credit_risk Администратора.
-- -----------------------------------------------------------------------------
DROP MATERIALIZED VIEW IF EXISTS mv_borrower_risk_mart;

CREATE MATERIALIZED VIEW mv_borrower_risk_mart AS
WITH latest_fin AS (
    SELECT DISTINCT ON (borrower_id)
        borrower_id,
        report_year,
        revenue,
        net_profit
    FROM financial_reports
    ORDER BY borrower_id, report_year DESC
),
internal_loans AS (
    SELECT
        borrower_id,
        COUNT(*) AS total_loans_count,
        COUNT(*) FILTER (WHERE status = 'ACTIVE') AS active_loans_count,
        COALESCE(SUM(principal_amount), 0) AS total_principal,
        COALESCE(SUM(outstanding_principal) FILTER (WHERE status = 'ACTIVE'), 0) AS active_debt
    FROM loans
    GROUP BY borrower_id
),
external_bureau AS (
    SELECT
        la.borrower_id,
        COUNT(bl.bureau_loan_id) AS bureau_loans_count,
        COALESCE(SUM(bl.overdue_amount), 0) AS bureau_overdue_total
    FROM loan_applications la
    LEFT JOIN bureau_loans bl ON bl.application_id = la.application_id
    GROUP BY la.borrower_id
)
SELECT
    b.borrower_id,
    la.income_type,
    la.declared_income,
    la.target AS historical_default_flag,
    lf.report_year,
    COALESCE(lf.revenue, 0)    AS revenue,
    COALESCE(lf.net_profit, 0) AS net_profit,
    COALESCE(il.total_loans_count, 0)  AS total_loans_count,
    COALESCE(il.active_loans_count, 0) AS active_loans_count,
    ROUND(COALESCE(il.active_debt, 0), 2) AS active_debt,
    COALESCE(eb.bureau_loans_count, 0) AS bureau_loans_count,
    ROUND(COALESCE(eb.bureau_overdue_total, 0), 2) AS bureau_overdue_total,
    ROUND(
        COALESCE(il.active_debt, 0) / NULLIF(lf.revenue, 0),
        4
    ) AS debt_to_revenue_ratio,
    CASE
        WHEN COALESCE(il.active_debt, 0) = 0 THEN 'LOW'
        WHEN COALESCE(lf.revenue, 0) <= 0 OR (il.active_debt / lf.revenue) > 0.50 THEN 'HIGH'
        WHEN (il.active_debt / lf.revenue) >= 0.20 THEN 'MEDIUM'
        ELSE 'LOW'
    END AS risk_level
FROM borrowers b
LEFT JOIN loan_applications la ON la.borrower_id = b.borrower_id
LEFT JOIN latest_fin lf        ON lf.borrower_id = b.borrower_id
LEFT JOIN internal_loans il    ON il.borrower_id = b.borrower_id
LEFT JOIN external_bureau eb   ON eb.borrower_id = b.borrower_id;

-- Обновление материализованной витрины данных:
REFRESH MATERIALIZED VIEW mv_borrower_risk_mart;