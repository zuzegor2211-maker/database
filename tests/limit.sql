\set VERBOSITY terse
\set ON_ERROR_STOP off
BEGIN;
SELECT borrower_id, report_year, revenue, revenue/2 AS max_loan
FROM public.financial_reports WHERE borrower_id=100001
ORDER BY report_year DESC LIMIT 1;
SAVEPOINT boundary;
INSERT INTO public.loans(borrower_id,loan_type_id,principal_amount)
VALUES (100001,1,2400000) RETURNING principal_amount;
SAVEPOINT too_much;
INSERT INTO public.loans(borrower_id,loan_type_id,principal_amount)
VALUES (100001,1,2400000.001);
\echo SQLSTATE :SQLSTATE
ROLLBACK TO too_much;
UPDATE public.loans SET principal_amount=2400001 WHERE loan_id=1;
\echo SQLSTATE :SQLSTATE
ROLLBACK TO boundary;
SELECT id, public.fn_calculate_credit_risk(id) AS risk
FROM (VALUES(100008),(200025),(200037)) AS samples(id);
ROLLBACK;
