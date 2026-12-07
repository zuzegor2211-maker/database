-- =============================================================================
-- Файл: sql/queries.sql
-- Проект: Кредитная база данных (Home Credit Default Risk)
-- Описание: 7 аналитических SQL-запросов, обезличенный VIEW (152-ФЗ) и
--           витрина данных MATERIALIZED VIEW + REFRESH.
-- Примечание: Если Аналитик уже добавил Запросы 1-3 и VIEW в своей ветке,
--             оставь его ЧАСТЬ 1 и допиши в конец файла ЧАСТЬ 2 (Запросы 4-7 + MV).
-- =============================================================================

-- =============================================================================
-- ЧАСТЬ 1: Базовые обязательные запросы (1-3) и обезличенный VIEW
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Запрос 1 (CTE + JOIN):
-- Цель: Вывести ТОП-5 заёмщиков по объёму чистой прибыли за последний отчётный
--       год с указанием общей суммы их непогашенных (ACTIVE) кредитов.
-- -----------------------------------------------------------------------------
WITH latest_year AS (
    SELECT MAX(report_year) AS max_year
    FROM financial_reports
),
active_debt AS (
    SELECT
        borrower_id,
        COUNT(*) AS active_loans_count,
        COALESCE(SUM(outstanding_principal), 0) AS total_unpaid_debt
    FROM loans
    WHERE status = 'ACTIVE'
    GROUP BY borrower_id
)
SELECT
    b.borrower_id,
    b.full_name,
    fr.report_year,
    fr.revenue,
    fr.net_profit,
    COALESCE(ad.active_loans_count, 0) AS active_loans_count,
    COALESCE(ad.total_unpaid_debt, 0)  AS total_unpaid_debt
FROM financial_reports fr
JOIN latest_year ly ON fr.report_year = ly.max_year
JOIN borrowers b    ON b.borrower_id = fr.borrower_id
LEFT JOIN active_debt ad ON ad.borrower_id = b.borrower_id
ORDER BY fr.net_profit DESC
LIMIT 5;

-- -----------------------------------------------------------------------------
-- Запрос 2 (подзапрос / агрегация по залогам):
-- Цель: Найти кредитные договоры, где суммарная оценочная стоимость обеспечения
--       (залога) меньше 80% от основной суммы кредита.
-- -----------------------------------------------------------------------------
SELECT
    l.loan_id,
    l.borrower_id,
    l.status,
    l.principal_amount,
    c.total_collateral_value,
    ROUND((c.total_collateral_value / NULLIF(l.principal_amount, 0)) * 100, 2) AS collateral_coverage_pct
FROM loans l
JOIN (
    SELECT
        loan_id,
        SUM(appraised_value) AS total_collateral_value
    FROM collaterals
    GROUP BY loan_id
) c ON c.loan_id = l.loan_id
WHERE l.principal_amount > 0
  AND c.total_collateral_value < l.principal_amount * 0.80
ORDER BY collateral_coverage_pct ASC
LIMIT 100;

-- -----------------------------------------------------------------------------
-- Запрос 3 (JOIN + GROUP BY):
-- Цель: Проанализировать структуру кредитного портфеля по типам продуктов и
--       статусам (число договоров, общая сумма выдач, остаток долга, средняя ставка).
-- -----------------------------------------------------------------------------
SELECT
    lt.source_system,
    lt.type_name,
    l.status,
    COUNT(*)                                AS loans_count,
    ROUND(SUM(l.principal_amount), 2)       AS total_principal,
    ROUND(SUM(l.outstanding_principal), 2)  AS total_outstanding,
    ROUND(AVG(l.interest_rate), 2)          AS avg_interest_rate
FROM loans l
JOIN loan_types lt ON lt.loan_type_id = l.loan_type_id
GROUP BY lt.source_system, lt.type_name, l.status
ORDER BY total_principal DESC NULLS LAST;

-- -----------------------------------------------------------------------------
-- VIEW (обезличенное представление для роли credit_analyst, 152-ФЗ):
-- Цель: Скрыть ПДн (full_name, tax_id) заёмщиков при аналитической работе.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW v_borrowers_anonymized AS
SELECT
    b.borrower_id,
    MD5(COALESCE(b.tax_id, b.borrower_id::text)) AS borrower_hash,
    la.income_type,
    la.declared_income,
    la.source_split,
    la.target
FROM borrowers b
LEFT JOIN loan_applications la ON la.borrower_id = b.borrower_id;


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