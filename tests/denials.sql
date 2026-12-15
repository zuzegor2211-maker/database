\set VERBOSITY terse
\set ON_ERROR_STOP off
SET ROLE credit_analyst;
SELECT * FROM public.v_borrowers_anonymized ORDER BY 1;
SELECT * FROM public.mv_borrower_risk_mart ORDER BY 1;
SELECT * FROM public.borrowers LIMIT 1;
DELETE FROM public.loans WHERE false;
SELECT * FROM public.guarantors LIMIT 1;
RESET ROLE;
SET ROLE credit_operator;
DELETE FROM public.payments WHERE false;
SELECT * FROM public.audit_log LIMIT 1;
RESET ROLE;
SET ROLE loan_committee;
UPDATE public.loans SET principal_amount=1 WHERE false;
RESET ROLE;
SET ROLE db_admin;
DELETE FROM public.audit_log WHERE false;
UPDATE public.audit_log SET changed_by='demo' WHERE false;
RESET ROLE;
