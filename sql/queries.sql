-- Базовые запросы по кредитной базе Home Credit. Запускать после sql/schema.sql.
-- Запросы 1-3 предназначены для кредитного комитета и проверки на учебной базе.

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

-- Запросы 4-7 и материализованная витрина добавляются после этого блока.
