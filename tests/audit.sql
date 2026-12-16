\set ON_ERROR_STOP on
BEGIN;
SET ROLE credit_operator;
INSERT INTO public.payments(installment_id,paid_day_offset,paid_amount,
                            source_part,source_row_number)
VALUES (1,-5,300,99,999);
UPDATE public.payments SET paid_amount=350
WHERE source_part=99 AND source_row_number=999;
RESET ROLE;
DELETE FROM public.payments
WHERE source_part=99 AND source_row_number=999;
SET ROLE db_admin;
SELECT operation, changed_by, old_data->>'paid_amount' AS old_sum,
       new_data->>'paid_amount' AS new_sum
FROM public.audit_log WHERE table_name='payments'
AND COALESCE(new_data,old_data)->>'source_part'='99'
ORDER BY audit_id;
SELECT COUNT(*) AS exposed_names_or_tax_ids FROM public.audit_log
WHERE new_data ?| ARRAY['full_name','tax_id']
   OR old_data ?| ARRAY['full_name','tax_id'];
RESET ROLE;
ROLLBACK;
